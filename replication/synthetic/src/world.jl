using DataFrames
using Dates
using Printf
using Random

const SYNTHETIC_SEED = 20260827
const SYNTHETIC_YEAR = 2015
const SYNTHETIC_DATE = Date(2015, 12, 31)
const SYNTHETIC_COUNTRIES = ["USA", "JPN", "DEU"]
const SYNTHETIC_COUNTRY_NAMES = Dict(
    "USA" => "USA",
    "JPN" => "JAPAN",
    "DEU" => "GERMANY",
)
const SYNTHETIC_SECTOR_OUTPUT = 1_000_000.0
const SYNTHETIC_FIRMS_PER_COUNTRY = 20
const SYNTHETIC_SEGMENTS_PER_FIRM = 2
const SYNTHETIC_SUBSEGMENTS_PER_SEGMENT = 2

function synthetic_sectors()
    return DataFrame(
        SECTOR_CODE = [
            "I00001", "I00002", "I00003", "I00004",
            "I00005", "I00006", "I00007", "I00008",
        ],
        SECTOR_CODE_DESC = [
            "Synthetic agriculture",
            "Synthetic mining",
            "Synthetic food manufacturing",
            "Synthetic pharmaceuticals",
            "Synthetic transport equipment",
            "Synthetic electric utility",
            "Synthetic wholesale trade",
            "Synthetic information services",
        ],
        SIC_CODE = [
            "0111", "1311", "2099", "2834",
            "3711", "4911", "5012", "7372",
        ],
        SIC_DESC = [
            "Wheat",
            "Crude petroleum and natural gas",
            "Food preparations",
            "Pharmaceutical preparations",
            "Motor vehicles",
            "Electric services",
            "Automobiles and other motor vehicles",
            "Prepackaged software",
        ],
        IPCC_CODE = [
            "SYN-IPCC-01", "SYN-IPCC-02", "SYN-IPCC-03", "SYN-IPCC-04",
            "SYN-IPCC-05", "SYN-IPCC-06", "SYN-IPCC-07", "SYN-IPCC-08",
        ],
        IEA_FLOW = [
            "SYNFLOW01", "SYNFLOW02", "SYNFLOW03", "SYNFLOW04",
            "SYNFLOW05", "SYNFLOW06", "SYNFLOW07", "SYNFLOW08",
        ],
        NAICS_CODE = [
            "111110", "211120", "311999", "325412",
            "336111", "221112", "423110", "511210",
        ],
    )
end

function build_synthetic_world(rng::AbstractRNG)
    sectors = synthetic_sectors()
    firm_rows = NamedTuple[]
    subsegment_rows = NamedTuple[]

    entity_number = 0
    for country in SYNTHETIC_COUNTRIES
        for firm_local in 1:SYNTHETIC_FIRMS_PER_COUNTRY
            entity_number += 1
            entity_id = @sprintf("SYN%04d-E", entity_number)
            proper_name = @sprintf("Synthetic Company %04d", entity_number)
            fsym_id = @sprintf("SYN%04d-S", entity_number)
            isin = @sprintf("ZZ%010d", entity_number)

            push!(firm_rows, (
                FACTSET_ENTITY_ID = entity_id,
                FSYM_ID = fsym_id,
                ISIN = isin,
                PROPER_NAME = proper_name,
                ISO_COUNTRY = country,
                LOCAL_INDEX = firm_local,
            ))

            for segment_local in 1:SYNTHETIC_SEGMENTS_PER_FIRM
                segment_id = string(entity_id, "_SEG", lpad(segment_local, 2, '0'))
                for sub_local in 1:SYNTHETIC_SUBSEGMENTS_PER_SEGMENT
                    sub_id = string(segment_id, "_SUB", lpad(sub_local, 2, '0'))
                    sector_index = mod(
                        3 * (firm_local - 1) + 2 * (segment_local - 1) + sub_local - 1,
                        nrow(sectors),
                    ) + 1
                    sales = 2_000.0 +
                        75.0 * firm_local +
                        125.0 * segment_local +
                        50.0 * sub_local +
                        10.0 * findfirst(==(country), SYNTHETIC_COUNTRIES)

                    push!(subsegment_rows, (
                        FACTSET_ENTITY_ID = entity_id,
                        FACTSET_ENTITY_ID_SEGMENT = segment_id,
                        FACTSET_ENTITY_ID_SEGMENT_SUB = sub_id,
                        PROPER_NAME = proper_name,
                        ISO_COUNTRY = country,
                        DATE = SYNTHETIC_DATE,
                        CURRENCY = "USD",
                        SECTOR_CODE = sectors.SECTOR_CODE[sector_index],
                        SECTOR_CODE_DESC = sectors.SECTOR_CODE_DESC[sector_index],
                        SIC_CODE = sectors.SIC_CODE[sector_index],
                        SIC_DESC = sectors.SIC_DESC[sector_index],
                        SALES = sales,
                    ))
                end
            end
        end
    end

    firms = DataFrame(firm_rows)
    subsegments = DataFrame(subsegment_rows)
    segments = combine(
        groupby(
            subsegments,
            [
                :FACTSET_ENTITY_ID,
                :FACTSET_ENTITY_ID_SEGMENT,
                :PROPER_NAME,
                :ISO_COUNTRY,
                :DATE,
                :CURRENCY,
            ],
        ),
        :SALES => sum => :SALES,
        :SIC_CODE => first => :SIC_CODE,
        :SIC_DESC => first => :SIC_DESC,
    )

    os_rows = NamedTuple[]
    for country in SYNTHETIC_COUNTRIES
        for sector in eachrow(sectors)
            named_sales = sum(
                subsegments[
                    (subsegments.ISO_COUNTRY .== country) .&
                    (subsegments.SECTOR_CODE .== sector.SECTOR_CODE),
                    :SALES,
                ],
            )
            os_sales = SYNTHETIC_SECTOR_OUTPUT - named_sales
            os_sales > 0 || error(
                "Named sales exceed sector output for $(country) $(sector.SECTOR_CODE)",
            )
            os_id = string("Others-", sector.SECTOR_CODE, "-S")
            push!(os_rows, (
                FACTSET_ENTITY_ID = os_id,
                FACTSET_ENTITY_ID_SEGMENT = os_id,
                FACTSET_ENTITY_ID_SEGMENT_SUB = os_id,
                PROPER_NAME = "other companies",
                ISO_COUNTRY = country,
                DATE = SYNTHETIC_DATE,
                CURRENCY = "USD",
                SECTOR_CODE = sector.SECTOR_CODE,
                SECTOR_CODE_DESC = sector.SECTOR_CODE_DESC,
                SIC_CODE = sector.SIC_CODE,
                SIC_DESC = sector.SIC_DESC,
                SALES = os_sales,
            ))
        end
    end
    os_subsegments = DataFrame(os_rows)

    node_source = vcat([
        vcat(
            subsegments[subsegments.ISO_COUNTRY .== country, :],
            os_subsegments[os_subsegments.ISO_COUNTRY .== country, :],
        ) for country in SYNTHETIC_COUNTRIES
    ]...)
    nodes = DataFrame(
        FACTSET_ENTITY_ID = String.(node_source.FACTSET_ENTITY_ID),
        SECTOR_CODE = String.(node_source.SECTOR_CODE),
        LABEL = String.(node_source.SECTOR_CODE_DESC),
        DATE = Date.(node_source.DATE),
        CURRENCY = String.(node_source.CURRENCY),
        ISO_COUNTRY = String.(node_source.ISO_COUNTRY),
        FACTSET_ENTITY_ID_SEGMENT = String.(node_source.FACTSET_ENTITY_ID_SEGMENT),
        PROPER_NAME = String.(node_source.PROPER_NAME),
        FACTSET_ENTITY_ID_SEGMENT_SUB = String.(
            node_source.FACTSET_ENTITY_ID_SEGMENT_SUB,
        ),
        FF_LABOR_EXP_modified_estimated_unconsolidated_cpq =
            0.25 .* Float64.(node_source.SALES),
        FF_EBIT_OPER_modified_estimated_unconsolidated_cpq =
            0.08 .* Float64.(node_source.SALES),
        FF_TAX_NON_INC_modified_estimated_unconsolidated_cpq =
            0.02 .* Float64.(node_source.SALES),
        FF_SUBSIDIES_modified_estimated_unconsolidated_cpq =
            zeros(Float64, nrow(node_source)),
        FF_DEP_AMORT_EXP_modified_estimated_unconsolidated_cpq =
            0.05 .* Float64.(node_source.SALES),
        FF_VALUE_ADDED_modified_estimated_unconsolidated_cpq =
            0.40 .* Float64.(node_source.SALES),
        FF_SALES_modified_estimated_unconsolidated_cpq =
            Float64.(node_source.SALES),
        FF_TOTAL_INTERMEDIATE_DEMAND_modified_estimated_unconsolidated_cpq =
            0.25 .* Float64.(node_source.SALES),
        FF_IMPORT_modified_estimated_unconsolidated_cpq =
            0.05 .* Float64.(node_source.SALES),
        FF_DOMESTIC_INTERMEDIATE_DEMAND_modified_estimated_unconsolidated_cpq =
            0.20 .* Float64.(node_source.SALES),
        ROW_SECTOR_CODE = String.(node_source.SECTOR_CODE),
        FACTSET_ENTITY_ID_SEGMENT_SUB_COMMODITY =
            string.(node_source.FACTSET_ENTITY_ID_SEGMENT_SUB, "_COM"),
        FF_COMMODITY_SALES_modified_estimated_unconsolidated_cpq =
            Float64.(node_source.SALES),
    )

    disclosure_sets = Dict{String,Vector{String}}()
    for country in SYNTHETIC_COUNTRIES
        country_firms = firms[firms.ISO_COUNTRY .== country, :]
        disclosure_sets[string("CDP_", country)] =
            String.(country_firms.FACTSET_ENTITY_ID[1:10])
    end
    usa_firms = firms[firms.ISO_COUNTRY .== "USA", :]
    jpn_firms = firms[firms.ISO_COUNTRY .== "JPN", :]
    disclosure_sets["EPA"] = String.(usa_firms.FACTSET_ENTITY_ID[9:15])
    disclosure_sets["METI"] = String.(jpn_firms.FACTSET_ENTITY_ID[10:15])

    return (
        rng = rng,
        countries = copy(SYNTHETIC_COUNTRIES),
        country_names = copy(SYNTHETIC_COUNTRY_NAMES),
        sectors = sectors,
        firms = firms,
        segments = segments,
        subsegments = subsegments,
        os_subsegments = os_subsegments,
        nodes = nodes,
        disclosure_sets = disclosure_sets,
    )
end

function cdp_entity_ids(world)
    ids = String[]
    for country in world.countries
        append!(ids, world.disclosure_sets[string("CDP_", country)])
    end
    return ids
end

function entity_rows(world, ids::AbstractVector{<:AbstractString})
    return world.firms[world.firms.FACTSET_ENTITY_ID .∈ (ids,), :]
end

function subsegment_rows(world, ids::AbstractVector{<:AbstractString})
    return world.subsegments[
        world.subsegments.FACTSET_ENTITY_ID .∈ (ids,),
        :,
    ]
end
