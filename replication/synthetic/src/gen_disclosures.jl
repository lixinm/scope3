using CSV
using DataFrames
using XLSX

function generate_cdp_inputs(world, base_path::AbstractString)
    data_dir = joinpath(base_path, "data", "GHG", "GHG_CDP")
    mkpath(data_dir)

    ids = cdp_entity_ids(world)
    firms = entity_rows(world, ids)
    scope1 = Dict{String,Float64}()
    scope2 = Dict{String,Float64}()
    for row in eachrow(firms)
        scope1[row.FACTSET_ENTITY_ID] = 450.0 + 5.0 * row.LOCAL_INDEX
        scope2[row.FACTSET_ENTITY_ID] = 4.0 + 0.1 * row.LOCAL_INDEX
    end

    g_cdp = DataFrame(
        account_name = String.(firms.PROPER_NAME),
        isin = String.(firms.ISIN),
        accounting_year = fill(SYNTHETIC_YEAR, nrow(firms)),
        g_S1 = [scope1[id] for id in firms.FACTSET_ENTITY_ID],
        g_S2 = Union{Missing,String}[
            string(scope2[id]) for id in firms.FACTSET_ENTITY_ID
        ],
        FACTSET_ENTITY_ID = String.(firms.FACTSET_ENTITY_ID),
    )
    write_csv(joinpath(data_dir, "g_CDP.csv"), g_cdp)

    regional_s1 = DataFrame(
        FACTSET_ENTITY_ID = String.(firms.FACTSET_ENTITY_ID),
        FISCAL_YEAR = fill(SYNTHETIC_YEAR, nrow(firms)),
        SUB_COUNTRY_ISO = String.(firms.ISO_COUNTRY),
        g_S1 = Union{Missing,Float64}[
            scope1[id] for id in firms.FACTSET_ENTITY_ID
        ],
    )
    regional_s2 = DataFrame(
        FACTSET_ENTITY_ID = String.(firms.FACTSET_ENTITY_ID),
        FISCAL_YEAR = fill(SYNTHETIC_YEAR, nrow(firms)),
        SUB_COUNTRY_ISO = String.(firms.ISO_COUNTRY),
        g_S2 = Union{Missing,Float64}[
            scope2[id] for id in firms.FACTSET_ENTITY_ID
        ],
    )
    write_csv(joinpath(data_dir, "subr_gS1_CDP.csv"), regional_s1)
    write_csv(joinpath(data_dir, "subr_gS2_CDP.csv"), regional_s2)

    g_s3 = DataFrame(
        isin = String.(firms.ISIN),
        g_S3_CDP_c = [
            90.0 + 2.0 * row.LOCAL_INDEX for row in eachrow(firms)
        ],
        FACTSET_ENTITY_ID = String.(firms.FACTSET_ENTITY_ID),
        accounting_year = fill(SYNTHETIC_YEAR, nrow(firms)),
    )
    write_csv(joinpath(data_dir, "g_CDP_S3.csv"), g_s3)

    upstream_rows = NamedTuple[]
    for row in eachrow(firms)
        for category in 1:2
            push!(upstream_rows, (
                account_name = row.PROPER_NAME,
                isin = row.ISIN,
                accounting_year = SYNTHETIC_YEAR,
                row = category,
                source = string("Synthetic upstream category ", category),
                value = 45.0 + 5.0 * category + row.LOCAL_INDEX,
                FACTSET_ENTITY_ID = row.FACTSET_ENTITY_ID,
            ))
        end
    end
    write_csv(
        joinpath(data_dir, "g_CDP_S3_upstream.csv"),
        DataFrame(upstream_rows),
    )
end

function epa_sector_codes(world, entity_id::String)
    rows = world.subsegments[
        world.subsegments.FACTSET_ENTITY_ID .== entity_id,
        :,
    ]
    return unique(String.(rows.SECTOR_CODE))
end

function generate_epa_inputs(world, base_path::AbstractString)
    data_dir = joinpath(base_path, "data", "GHG", "US")
    mkpath(data_dir)

    epa_ids = world.disclosure_sets["EPA"]
    cdp_ids = Set(cdp_entity_ids(world))
    facility_rows = NamedTuple[]
    naics_rows = NamedTuple[]
    facility_id = 900_000

    sector_to_naics = Dict(
        row.SECTOR_CODE => row.NAICS_CODE for row in eachrow(world.sectors)
    )
    all_sector_codes = String.(world.sectors.SECTOR_CODE)

    for (position, entity_id) in enumerate(epa_ids)
        entity = world.firms[
            world.firms.FACTSET_ENTITY_ID .== entity_id,
            :,
        ][1, :]
        eio_codes = epa_sector_codes(world, entity_id)

        mapped_codes = if position == 3
            copy(eio_codes)                         # Case I after CDP exclusion
        elseif position == 4
            [first(eio_codes)]                     # Case II
        elseif position == 5
            outside = first(setdiff(all_sector_codes, eio_codes))
            [first(eio_codes), outside]             # Case III
        else
            [first(eio_codes)]
        end

        for sector_code in mapped_codes
            facility_id += 1
            push!(naics_rows, (
                GHGRP_ID = facility_id,
                NAICS_CODE = sector_to_naics[sector_code],
            ))
            push!(facility_rows, (
                GHGRP_ID = facility_id,
                Facility_name = string("Synthetic Facility ", facility_id),
                FACTSET_ENTITY_ID = entity_id,
                PROPER_NAME = entity.PROPER_NAME,
                GHG_type = "CO2",
                g_f = entity_id in cdp_ids ? 150.0 : 225.0,
                matching_source = "synthetic deterministic match",
            ))
        end
    end

    naics = DataFrame(naics_rows)
    naics_path = joinpath(data_dir, "f_NAISC.xlsx")
    XLSX.writetable(
        naics_path,
        naics;
        overwrite=true,
        sheetname=string(SYNTHETIC_YEAR),
    )
    write_csv(
        joinpath(data_dir, "g_EPA_f_$(SYNTHETIC_YEAR).csv"),
        DataFrame(facility_rows),
    )
end

function generate_meti_inputs(world, base_path::AbstractString)
    data_dir = joinpath(base_path, "data", "GHG")
    mkpath(data_dir)

    n = nrow(world.sectors)
    meti_sector = DataFrame(
        SECTOR_CODE = String.(world.sectors.SECTOR_CODE),
        SECTOR_CODE_DESC = String.(world.sectors.SECTOR_CODE_DESC),
        x = fill(SYNTHETIC_SECTOR_OUTPUT, n),
        B = Union{Missing,Int64}[missing for _ in 1:n],
        CO2 = fill(20_000.0, n),
        N2O = Union{Missing,Float64}[fill(2_000.0, n)...],
        CH4 = Union{Missing,Float64}[fill(8_000.0, n)...],
        HFCs = Union{Missing,Float64}[fill(0.0, n)...],
        PFCs = Union{Missing,Float64}[fill(0.0, n)...],
        SF6 = Union{Missing,Float64}[fill(0.0, n)...],
        NF3 = Union{Missing,Float64}[fill(0.0, n)...],
        GHG6 = fill(30_000.0, n),
    )
    write_csv(
        joinpath(data_dir, "JPN_METI_$(SYNTHETIC_YEAR)_g_i.csv"),
        meti_sector,
    )

    meti_ids = world.disclosure_sets["METI"]
    rows = subsegment_rows(world, meti_ids)
    entity_names = Dict(
        row.FACTSET_ENTITY_ID => row.PROPER_NAME for row in eachrow(world.firms)
    )
    sector_numbers = Dict(
        row.SECTOR_CODE => 100_000 + i for (i, row) in enumerate(eachrow(world.sectors))
    )
    meti_company = DataFrame(
        FACTSET_ENTITY_ID_SEGMENT_SUB =
            String.(rows.FACTSET_ENTITY_ID_SEGMENT_SUB),
        PROPER_NAME = [
            entity_names[id] for id in rows.FACTSET_ENTITY_ID
        ],
        SECTOR_CODE = [
            sector_numbers[code] for code in rows.SECTOR_CODE
        ],
        g_S1 = fill(100.0, nrow(rows)),
    )
    write_csv(
        joinpath(data_dir, "JPN_METI_$(SYNTHETIC_YEAR)_gS1.csv"),
        meti_company,
    )
end

function generate_disclosure_inputs(world, base_path::AbstractString)
    generate_cdp_inputs(world, base_path)
    generate_epa_inputs(world, base_path)
    generate_meti_inputs(world, base_path)
    return nothing
end
