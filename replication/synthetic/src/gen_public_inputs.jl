using CSV
using DataFrames
using JLD2
using JSON

function ensure_parent(path::AbstractString)
    mkpath(dirname(path))
    return path
end

function write_csv(path::AbstractString, df::AbstractDataFrame)
    ensure_parent(path)
    CSV.write(path, df)
    return path
end

function generate_iea_inputs(world, base_path::AbstractString)
    data_dir = joinpath(base_path, "data", "GHG", "IEA")
    mkpath(data_dir)

    products = ["SYNFUELA", "SYNFUELB"]
    iea_rows = NamedTuple[]
    for country in vcat(world.countries, ["WORLD"])
        for sector in eachrow(world.sectors)
            for product in products
                value = country == "WORLD" ? 20_000_000.0 : 5_000_000.0
                push!(iea_rows, (
                    COUNTRY = country == "WORLD" ? "WORLD" : world.country_names[country],
                    PRODUCT = product,
                    YEAR = SYNTHETIC_YEAR,
                    FLOW = sector.IEA_FLOW,
                    UNIT = "TJ",
                    VALUE = value,
                ))
            end
        end
    end
    write_csv(joinpath(data_dir, "IEA_all.csv"), DataFrame(iea_rows))

    concordance_rows = NamedTuple[]
    for row_number in 1:1127
        sector_index = mod(row_number - 1, nrow(world.sectors)) + 1
        sector = world.sectors[sector_index, :]
        push!(concordance_rows, (
            FLOW = sector.IEA_FLOW,
            FLOW_LONG = string("Synthetic flow ", sector_index),
            SIC_CODE = sector.SIC_CODE,
            SIC_DESC = sector.SIC_DESC,
        ))
    end
    write_csv(
        joinpath(data_dir, "concordance_IEA_SIC.csv"),
        DataFrame(concordance_rows),
    )

    factors = DataFrame(
        PRODUCT = Union{Missing,String}["SYNFUELA", "SYNFUELB"],
        PRODUCT_LONG = ["Synthetic fuel A", "Synthetic fuel B"],
        CO2 = [2, 2],
        CH4_kg = [0, 0],
        N2O_kg = [0.0, 0.0],
        CH4 = [0, 0],
        N2O = [0, 0],
        Column8 = [missing, missing],
        Column9 = [missing, missing],
        carbon_contents = Union{Missing,Float64}[missing, missing],
        Column11 = Union{Missing,Int64}[missing, missing],
    )
    write_csv(joinpath(data_dir, "energy_emission_factor.csv"), factors)
end

function generate_edgar_inputs(world, base_path::AbstractString)
    data_dir = joinpath(base_path, "data", "GHG", "Edgar")
    mkpath(data_dir)

    ipcc_sic = DataFrame(
        IPCC_CODE = String.(world.sectors.IPCC_CODE),
        SIC_CODE = String.(world.sectors.SIC_CODE),
    )
    write_csv(joinpath(data_dir, "df_ipcc_sic.csv"), ipcc_sic)

    non_co2_rows = NamedTuple[]
    co2_rows = NamedTuple[]
    for country in world.countries
        for sector in eachrow(world.sectors)
            push!(non_co2_rows, (
                ISO_COUNTRY = country,
                IPCC_CODE = sector.IPCC_CODE,
                non_CO2 = 10_000.0,
            ))
            push!(co2_rows, (
                ISO_COUNTRY = country,
                IPCC_CODE = sector.IPCC_CODE,
                CO2 = 20_000.0,
            ))
        end
    end
    write_csv(joinpath(data_dir, "df_non_CO2.csv"), DataFrame(non_co2_rows))
    write_csv(joinpath(data_dir, "df_EDGAR_CO2.csv"), DataFrame(co2_rows))
end

function generate_reference_inputs(world, base_path::AbstractString)
    related_dir = joinpath(base_path, "data", "GHG_related")
    tmp_dir = joinpath(base_path, "data", "tmp_files")
    app_dir = joinpath(base_path, "data", "for_app")
    mkpath(related_dir)
    mkpath(tmp_dir)
    mkpath(app_dir)

    country_rows = Any[]
    country_meta = Dict(
        "USA" => ("US", "United States"),
        "JPN" => ("JP", "Japan"),
        "DEU" => ("DE", "Germany"),
    )
    for country in world.countries
        alpha2, name = country_meta[country]
        push!(country_rows, Dict(
            "alpha2Code" => alpha2,
            "alpha3Code" => country,
            "borders" => String[],
            "capital" => string("Synthetic capital ", country),
            "currencies" => Any[],
            "flag" => "",
            "languages" => Any[],
            "name" => name,
            "population" => 0,
            "region" => "Synthetic",
            "subregion" => "Synthetic",
            "timezones" => String[],
        ))
    end
    country_path = joinpath(related_dir, "gistfile1.txt")
    open(country_path, "w") do io
        JSON.print(io, country_rows, 2)
        write(io, '\n')
    end

    bea = DataFrame(
        BEA = String.(world.sectors.SECTOR_CODE),
        BEA_DESC = String.(world.sectors.SECTOR_CODE_DESC),
        NAICS_2012 = parse.(Int, world.sectors.NAICS_CODE),
        NAICS_2012_DESC = String.(world.sectors.SECTOR_CODE_DESC),
        NAICS_2017 = parse.(Int, world.sectors.NAICS_CODE),
        NAICS_2017_DESC = String.(world.sectors.SECTOR_CODE_DESC),
    )
    write_csv(
        joinpath(tmp_dir, "bea_naics_2012_2017_concordance.csv"),
        bea,
    )

    df_SIC_desc = DataFrame(
        SIC_CODE = Union{Missing,String}[String(x) for x in world.sectors.SIC_CODE],
        SIC_DESC = String.(world.sectors.SIC_DESC),
    )
    sic_path = joinpath(tmp_dir, "df_SIC_desc.jld2")
    @save sic_path df_SIC_desc

    modified_segments = world.segments[1:2, :]
    p_sic_mod = DataFrame(
        FACTSET_ENTITY_ID_SEGMENT =
            String.(modified_segments.FACTSET_ENTITY_ID_SEGMENT),
        FF_SIC_CODE = parse.(Int, modified_segments.SIC_CODE),
        PROPER_NAME = String.(modified_segments.PROPER_NAME),
        ISO_COUNTRY = String.(modified_segments.ISO_COUNTRY),
        SIC_mod = parse.(Int, modified_segments.SIC_CODE),
    )
    write_csv(joinpath(app_dir, "p_SIC_mod.csv"), p_sic_mod)
end

function generate_public_style_inputs(world, base_path::AbstractString)
    generate_iea_inputs(world, base_path)
    generate_edgar_inputs(world, base_path)
    generate_reference_inputs(world, base_path)
    return nothing
end
