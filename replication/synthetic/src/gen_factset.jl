using CSV
using DataFrames
using JLD2

function generate_factset_concordances(world, data_root::AbstractString)
    concordance = DataFrame(
        FSYM_ID = String.(world.firms.FSYM_ID),
        FACTSET_ENTITY_ID = String.(world.firms.FACTSET_ENTITY_ID),
    )
    targets = [
        joinpath(data_root, "FactSet", "Financial", "ff_sec_entity.txt"),
        joinpath(data_root, "FactSet", "Shipping", "sc_ship_sec_entity.txt"),
        joinpath(data_root, "FactSet", "Supplychain", "ent_scr_sec_entity.txt"),
    ]
    for target in targets
        mkpath(dirname(target))
        CSV.write(target, concordance, delim='|')
    end
end

function synthetic_segment_table(world)
    fsym = Dict(
        row.FACTSET_ENTITY_ID => row.FSYM_ID for row in eachrow(world.firms)
    )
    return DataFrame(
        FSYM_ID = [fsym[id] for id in world.segments.FACTSET_ENTITY_ID],
        DATE = Date.(world.segments.DATE),
        FF_SEGMENT_TYPE = fill("BUS", nrow(world.segments)),
        FF_SEGMENT_NUM = [
            parse(Int, split(segment_id, "SEG")[end])
            for segment_id in world.segments.FACTSET_ENTITY_ID_SEGMENT
        ],
        CURRENCY = String.(world.segments.CURRENCY),
        LABEL = String.(world.segments.SIC_DESC),
        SALES = Float64.(world.segments.SALES),
        FF_SIC_CODE = parse.(Int, world.segments.SIC_CODE),
        FACTSET_ENTITY_ID = String.(world.segments.FACTSET_ENTITY_ID),
        ISO_COUNTRY = String.(world.segments.ISO_COUNTRY),
        FACTSET_ENTITY_ID_SEGMENT =
            String.(world.segments.FACTSET_ENTITY_ID_SEGMENT),
        PROPER_NAME = String.(world.segments.PROPER_NAME),
    )
end

function generate_segment_base(world, data_root::AbstractString)
    segment_table = synthetic_segment_table(world)
    industry_full = select(
        segment_table,
        [
            :PROPER_NAME,
            :FACTSET_ENTITY_ID,
            :FACTSET_ENTITY_ID_SEGMENT,
            :LABEL,
            :FF_SIC_CODE,
            :SALES,
            :ISO_COUNTRY,
            :DATE,
        ],
    )
    industry_long = DataFrame(
        ISO_COUNTRY = String.(industry_full.ISO_COUNTRY),
        FACTSET_ENTITY_ID = String.(industry_full.FACTSET_ENTITY_ID),
        PROPER_NAME = String.(industry_full.PROPER_NAME),
        LABEL = String.(industry_full.LABEL),
        SECTOR_CODE = [
            world.sectors.SECTOR_CODE[
                findfirst(==(lpad(string(code), 4, '0')), world.sectors.SIC_CODE)
            ]
            for code in industry_full.FF_SIC_CODE
        ],
    )

    empty_alt = DataFrame(
        FSYM_ID = String[],
        LABEL = Union{Missing,String}[],
        NSALES_CASE = Union{Missing,String}[],
        SALES_alt = Union{Missing,Float64}[],
    )
    empty_full = DataFrame(
        FSYM_ID = String[],
        LABEL = Union{Missing,String}[],
        NSALES_CASE = Union{Missing,String}[],
    )

    nt_arranged_base_segment = (
        industry_mapping = (
            full = industry_full,
            full_long = industry_long,
            full_long_mod = copy(industry_long),
        ),
        segment = (
            ff_segbus_af_watt_sales_va_conv_segment = segment_table,
            df_nsales_alt = (
                alt = empty_alt,
                full = empty_full,
            ),
        ),
    )

    output_dir = joinpath(data_root, "tmp")
    mkpath(output_dir)
    output_path = joinpath(
        output_dir,
        "nt_arranged_base_segment_20260827.jld2",
    )
    @save output_path nt_arranged_base_segment
end

function generate_factset_inputs(world, data_root::AbstractString)
    generate_factset_concordances(world, data_root)
    generate_segment_base(world, data_root)
    return nothing
end
