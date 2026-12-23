# ============================================================================
# scope1_generate.jl — Generate subsegment-level Scope 1 for one country.
#
# Paper reference: SI S2 (full section) + Main text Eq. 1-2
#
# Orchestrates:
#   1. Load sector-level i_x_g → compute DICT_intst
#   2. Run CDP estimation (scope1_cdp.jl)
#   3. If USA: run EPA estimation (scope1_epa.jl)
#   4. If JPN: append MOE data
#   5. Compute OS residual (Eq. 2)
#   6. Return df_q with columns: FACTSET_ENTITY_ID_SEGMENT_SUB, g_S1, SOURCE_S1, ISO_COUNTRY
# ============================================================================

"""
    generate_scope1_country(country, yr, country_io, emrio_data,
                            cdp_data, meti_data, base_path, GHG_type)

Generate subsegment-level Scope 1 emissions for one country.

# Arguments
- `country`     : ISO 3-letter country code
- `yr`          : Analysis year
- `country_io`  : Output of `load_country_io()` for this country
- `emrio_data`  : Output of `load_emrio()`
- `cdp_data`    : Output of `load_cdp_data()`
- `meti_data`   : Japan MOE DataFrame (or nothing if not JPN)
- `base_path`   : BASE_PATH from config
- `GHG_type`    : "GHG6"

# Returns
`df_q` DataFrame with columns:
  FACTSET_ENTITY_ID_SEGMENT_SUB, g_S1, SOURCE_S1, ISO_COUNTRY
"""
function generate_scope1_country(
    country::String, yr::Int,
    country_io, emrio_data,
    cdp_data, meti_data,
    base_path::String, output_path::String, GHG_type::String,
    ;
    i_x_g_override::Union{DataFrame,Nothing}=nothing,
    clip_negative_os::Bool=false,
    return_diagnostics::Bool=false,
)
    sales_cpq = country_io.sales_cpq
    col_SIC = country_io.col_SIC

    # --- Load sector-level emissions ---
    if i_x_g_override !== nothing
        i_x_g = copy(i_x_g_override)
    elseif country == "JPN" && yr == 2015
        # Japan uses 3EID data directly
        i_x_g = CSV.read(joinpath(base_path, "data/GHG/JPN_METI_2015_g_i.csv"), DataFrame, types = Dict(:SECTOR_CODE => String))
    else
        # Other countries use Step 1 output
        i_x_g = CSV.read(joinpath(output_path, "i_x_g/$(yr)/$(country).csv"), DataFrame, types = Dict(:SECTOR_CODE => String))
    end

    # Eq. S3-1 (partial): sector emission intensity = GHG6 / output
    i_intst = replace(i_x_g[:, Symbol(GHG_type)] ./ i_x_g.x, NaN => 0)
    DICT_intst = Dict(zip(i_x_g.SECTOR_CODE, i_intst))

    # --- CDP-based Scope 1 estimation (SI S2.1) ---
    df_NOS = estimate_scope1_cdp(
        country, yr, sales_cpq, cdp_data,
        emrio_data.df_p_all, col_SIC, i_x_g, DICT_intst, GHG_type,
    )

    # --- EPA-based Scope 1 for USA (SI S2.3) ---
    if country == "USA"
        df_NOS = estimate_scope1_epa(
            country, yr, sales_cpq, emrio_data.info_qd,
            df_NOS, DICT_intst, i_x_g, cdp_data.g_CDP_c, base_path, output_path,
            i_x_g_override = i_x_g_override,
        )
    end

    # Include only MOE subsegments present in the EMRIO and not covered by CDP.
    if country == "JPN" && meti_data !== nothing
        id = :FACTSET_ENTITY_ID_SEGMENT_SUB
        moe = antijoin(meti_data, df_NOS, on = id)
        # Use the same sector and sales as the EMRIO accounts in Step 3.
        moe = innerjoin(
            moe[:, [id, :g_S1]],
            sales_cpq[:, [id, :SECTOR_CODE, :FF_SALES_modified_estimated_unconsolidated_cpq]],
            on = id, validate = (true, true),
        )
        moe[!, :SOURCE_S1] .= "METI"
        append!(df_NOS, moe)
    end

    # --- Select output columns ---
    df_q = @linq df_NOS |> select(:FACTSET_ENTITY_ID_SEGMENT_SUB, :g_S1, :SOURCE_S1)

    # --- Eq. 2 (main text): OS residual = sector_total − Σ NOS ---
    j_NOS = combine(groupby(df_NOS, :SECTOR_CODE)) do sdf
        DataFrame(
            g_NOS = sum(sdf.g_S1),
            x_NOS = sum(sdf.FF_SALES_modified_estimated_unconsolidated_cpq),
        )
    end
    Dict_g_NOS = Dict(zip(j_NOS.SECTOR_CODE, j_NOS.g_NOS))
    Dict_x_NOS = Dict(zip(j_NOS.SECTOR_CODE, j_NOS.x_NOS))

    g_OS_pre_clip = replace(
        i_x_g.GHG6 .- [get(Dict_g_NOS, key, 0.0) for key in i_x_g.SECTOR_CODE],
        NaN => 0.0,
    )
    clipped_OS_mass = clip_negative_os ? sum(max.(-g_OS_pre_clip, 0.0)) : 0.0
    i_x_g.g_OS = clip_negative_os ? max.(g_OS_pre_clip, 0.0) : g_OS_pre_clip
    i_x_g.x_OS = i_x_g.x .- [get(Dict_x_NOS, key, 0.0) for key in i_x_g.SECTOR_CODE]

    # Create "Others-{SECTOR_CODE}-S" entries
    df_q_OS = DataFrame(FACTSET_ENTITY_ID_SEGMENT_SUB = String[], g_S1 = Float64[], SOURCE_S1 = String[])
    for row in eachrow(i_x_g)
        names_OS = string("Others-", row.SECTOR_CODE, "-S")
        push!(df_q_OS, [names_OS, row.g_OS, ""])
    end
    append!(df_q, df_q_OS)

    # Add country code
    df_q[!, :ISO_COUNTRY] .= country

    if return_diagnostics
        return (
            df_q = df_q,
            clipped_OS_mass = clipped_OS_mass,
            negative_OS_mass_pre_clip = sum(max.(-g_OS_pre_clip, 0.0)),
        )
    end

    return df_q
end
