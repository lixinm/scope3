using CSV
using DataFrames
using Dates
using JSON
using Printf

const REFERENCE_SCHEMA_VERSION = 1
const REFERENCE_OUTPUT_VERSION = "20260827"

function reference_input_dir(data_root::AbstractString)
    return joinpath(
        data_root,
        "IO", "EIO", "EMRIO", string(SYNTHETIC_YEAR), "reference_inputs",
    )
end

function synthetic_hs_unit_values(world)
    rows = NamedTuple[]
    for (index, sector) in enumerate(eachrow(world.sectors))
        push!(rows, (
            HS_CODE = @sprintf("SYNHS%02d", index),
            SECTOR_CODE = string(sector.SECTOR_CODE),
            UNIT_VALUE_USD_PER_KG = 1.25 + 0.25 * index,
        ))
    end
    return DataFrame(rows)
end

function synthetic_node_accounts(world)
    accounts = copy(world.nodes)
    insertcols!(accounts, 1, :NODE_TYPE => [
        startswith(string(id), "Others-") ? "OS" : "NOS"
        for id in accounts.FACTSET_ENTITY_ID
    ])
    insertcols!(accounts, 1, :NODE_INDEX => collect(1:nrow(accounts)))
    return accounts
end

function synthetic_sector_transactions(world)
    rows = NamedTuple[]
    sector_codes = String.(world.sectors.SECTOR_CODE)
    for supplier_country in world.countries
        for supplier_sector in sector_codes
            for customer_country in world.countries
                for customer_sector in sector_codes
                    same_country = supplier_country == customer_country
                    same_sector = supplier_sector == customer_sector
                    value = if same_country
                        same_sector ? 100_000.0 : 20_000.0
                    else
                        same_sector ? 10_000.0 : 2_000.0
                    end
                    push!(rows, (
                        SUPPLIER_COUNTRY = supplier_country,
                        SUPPLIER_SECTOR_CODE = supplier_sector,
                        CUSTOMER_COUNTRY = customer_country,
                        CUSTOMER_SECTOR_CODE = customer_sector,
                        TRANSACTION_VALUE_USD = value,
                    ))
                end
            end
        end
    end
    return DataFrame(rows)
end

function firms_for_country(world, country::AbstractString)
    rows = world.firms[world.firms.ISO_COUNTRY .== country, :]
    return sort(rows, :LOCAL_INDEX)
end

function entity_sector(world, entity_id::AbstractString, offset::Int=1)
    rows = world.subsegments[
        world.subsegments.FACTSET_ENTITY_ID .== entity_id,
        :,
    ]
    nrow(rows) > 0 || error("No synthetic subsegment for $entity_id")
    return string(rows[mod(offset - 1, nrow(rows)) + 1, :SECTOR_CODE])
end

function synthetic_link_tables(world, hs_values::DataFrame)
    hs_by_sector = Dict(
        string(row.SECTOR_CODE) => string(row.HS_CODE)
        for row in eachrow(hs_values)
    )

    revenue_rows = NamedTuple[]
    binary_rows = NamedTuple[]
    bol_value_rows = NamedTuple[]
    bol_weight_rows = NamedTuple[]
    bol_binary_rows = NamedTuple[]

    for country in world.countries
        firms = firms_for_country(world, country)
        for local_index in 1:5
            supplier = string(firms[local_index, :FACTSET_ENTITY_ID])
            customer = string(firms[local_index + 5, :FACTSET_ENTITY_ID])
            push!(revenue_rows, (
                RELATIONSHIP_ID = @sprintf("SYN-B2B-REV-%s-%02d", country, local_index),
                SUPPLIER_ENTITY_ID = supplier,
                CUSTOMER_ENTITY_ID = customer,
                START_DATE = Date(SYNTHETIC_YEAR, 1, 1),
                END_DATE = SYNTHETIC_DATE,
                REVENUE_PERCENT = 0.20 + 0.02 * local_index,
            ))
        end
        for local_index in 6:10
            supplier = string(firms[local_index, :FACTSET_ENTITY_ID])
            customer = string(firms[local_index + 5, :FACTSET_ENTITY_ID])
            push!(binary_rows, (
                RELATIONSHIP_ID = @sprintf("SYN-B2B-BIN-%s-%02d", country, local_index),
                SUPPLIER_ENTITY_ID = supplier,
                CUSTOMER_ENTITY_ID = customer,
                START_DATE = Date(SYNTHETIC_YEAR, 1, 1),
                END_DATE = SYNTHETIC_DATE,
                RELATIONSHIP_PRESENT = 1,
            ))
        end
        # Deliberately overlap one numeric relationship. Step 0 must retain
        # the revenue-derived value and ignore binary support on those cells.
        push!(binary_rows, (
            RELATIONSHIP_ID = @sprintf("SYN-B2B-BIN-OVERLAP-%s", country),
            SUPPLIER_ENTITY_ID = string(firms[1, :FACTSET_ENTITY_ID]),
            CUSTOMER_ENTITY_ID = string(firms[6, :FACTSET_ENTITY_ID]),
            START_DATE = Date(SYNTHETIC_YEAR, 1, 1),
            END_DATE = SYNTHETIC_DATE,
            RELATIONSHIP_PRESENT = 1,
        ))
    end

    country_count = length(world.countries)
    for (country_index, exporter_country) in enumerate(world.countries)
        importer_country = world.countries[mod(country_index, country_count) + 1]
        exporters = firms_for_country(world, exporter_country)
        importers = firms_for_country(world, importer_country)

        for local_index in 1:5
            exporter = string(exporters[local_index, :FACTSET_ENTITY_ID])
            importer = string(importers[local_index + 5, :FACTSET_ENTITY_ID])
            sector = entity_sector(world, exporter, local_index)
            push!(bol_value_rows, (
                BOL_ID = @sprintf(
                    "SYN-BOL-VAL-%s-%s-%02d",
                    exporter_country,
                    importer_country,
                    local_index,
                ),
                EXPORTER_ENTITY_ID = exporter,
                IMPORTER_ENTITY_ID = importer,
                EXPORTER_COUNTRY = exporter_country,
                IMPORTER_COUNTRY = importer_country,
                SHIPMENT_DATE = Date(SYNTHETIC_YEAR, 3, local_index),
                HS_CODE = hs_by_sector[sector],
                WEIGHT_KG = 3.0 + local_index,
                TRANSACTION_VALUE_USD = 8.0 + 2.0 * local_index,
            ))
        end

        for local_index in 6:10
            exporter = string(exporters[local_index, :FACTSET_ENTITY_ID])
            importer = string(importers[local_index + 5, :FACTSET_ENTITY_ID])
            sector = entity_sector(world, exporter, local_index)
            push!(bol_weight_rows, (
                BOL_ID = @sprintf(
                    "SYN-BOL-WGT-%s-%s-%02d",
                    exporter_country,
                    importer_country,
                    local_index,
                ),
                EXPORTER_ENTITY_ID = exporter,
                IMPORTER_ENTITY_ID = importer,
                EXPORTER_COUNTRY = exporter_country,
                IMPORTER_COUNTRY = importer_country,
                SHIPMENT_DATE = Date(SYNTHETIC_YEAR, 6, local_index),
                HS_CODE = hs_by_sector[sector],
                WEIGHT_KG = 1.0 + 0.4 * local_index,
            ))
        end

        for local_index in 11:15
            exporter = string(exporters[local_index, :FACTSET_ENTITY_ID])
            importer = string(importers[local_index + 5, :FACTSET_ENTITY_ID])
            push!(bol_binary_rows, (
                BOL_ID = @sprintf(
                    "SYN-BOL-BIN-%s-%s-%02d",
                    exporter_country,
                    importer_country,
                    local_index,
                ),
                EXPORTER_ENTITY_ID = exporter,
                IMPORTER_ENTITY_ID = importer,
                EXPORTER_COUNTRY = exporter_country,
                IMPORTER_COUNTRY = importer_country,
                SHIPMENT_DATE = Date(SYNTHETIC_YEAR, 9, local_index - 10),
                RELATIONSHIP_PRESENT = 1,
            ))
        end
        # This company pair also occurs in the valued BoL table. Only the
        # non-valued expanded cells remain eligible binary support.
        push!(bol_binary_rows, (
            BOL_ID = @sprintf(
                "SYN-BOL-BIN-OVERLAP-%s-%s",
                exporter_country,
                importer_country,
            ),
            EXPORTER_ENTITY_ID = string(exporters[1, :FACTSET_ENTITY_ID]),
            IMPORTER_ENTITY_ID = string(importers[6, :FACTSET_ENTITY_ID]),
            EXPORTER_COUNTRY = exporter_country,
            IMPORTER_COUNTRY = importer_country,
            SHIPMENT_DATE = Date(SYNTHETIC_YEAR, 9, 20),
            RELATIONSHIP_PRESENT = 1,
        ))
    end

    return (
        b2b_revenue_percent = DataFrame(revenue_rows),
        b2b_binary = DataFrame(binary_rows),
        bol_weight_hs_usd = DataFrame(bol_value_rows),
        bol_weight_only = DataFrame(bol_weight_rows),
        bol_binary = DataFrame(bol_binary_rows),
    )
end

function write_reference_manifest(input_dir::AbstractString)
    payload = Dict{String,Any}(
        "synthetic_only" => true,
        "reference_implementation" => true,
        "schema_version" => REFERENCE_SCHEMA_VERSION,
        "year" => SYNTHETIC_YEAR,
        "currency" => "USD",
        "output_filename" => REFERENCE_OUTPUT_VERSION * ".jld2",
        "source_method" => Dict(
            "citation" => "Katafuchi et al., Nature Communications 16, 11158 (2025)",
            "doi" => "10.1038/s41467-025-66083-2",
            "relevant_sections" => ["S3", "S8", "S9"],
        ),
        "scope_note" => (
            "Small synthetic reference implementation of the documented " *
            "link valuation, NOS/OS residual allocation, and balancing logic; " *
            "not the production EMRIO construction system."
        ),
        "files" => Dict(
            "node_accounts" => "node_accounts.csv",
            "sector_transactions" => "sector_transactions.csv",
            "b2b_revenue_percent" => "b2b_revenue_percent.csv",
            "b2b_binary" => "b2b_binary.csv",
            "bol_weight_hs_usd" => "bol_weight_hs_usd.csv",
            "bol_weight_only" => "bol_weight_only.csv",
            "bol_binary" => "bol_binary.csv",
            "hs_unit_values" => "hs_unit_values.csv",
        ),
        "algorithm_parameters" => Dict(
            "revenue_percent_divisor" => 100.0,
            "row_export_share" => 0.005,
            "column_import_share" => 0.005,
            "row_rest_of_world_output" => 10_000_000.0,
            "column_rest_of_world_output" => 10_000_000.0,
            "rest_of_world_internal_transaction" => 1_000_000.0,
            "binary_support_prior_multiplier" => 4.0,
            "ras_tolerance" => 1.0e-12,
            "ras_max_iterations" => 10_000,
            "maximum_technical_coefficient_column_sum" => 0.6,
        ),
    )

    manifest_path = joinpath(input_dir, "manifest.json")
    open(manifest_path, "w") do io
        JSON.print(io, payload, 2)
        write(io, '\n')
    end
    return manifest_path
end

function generate_emrio_reference_inputs(world, data_root::AbstractString)
    input_dir = reference_input_dir(data_root)
    mkpath(input_dir)

    accounts = synthetic_node_accounts(world)
    sector_transactions = synthetic_sector_transactions(world)
    hs_values = synthetic_hs_unit_values(world)
    links = synthetic_link_tables(world, hs_values)

    CSV.write(joinpath(input_dir, "node_accounts.csv"), accounts)
    CSV.write(joinpath(input_dir, "sector_transactions.csv"), sector_transactions)
    CSV.write(joinpath(input_dir, "b2b_revenue_percent.csv"), links.b2b_revenue_percent)
    CSV.write(joinpath(input_dir, "b2b_binary.csv"), links.b2b_binary)
    CSV.write(joinpath(input_dir, "bol_weight_hs_usd.csv"), links.bol_weight_hs_usd)
    CSV.write(joinpath(input_dir, "bol_weight_only.csv"), links.bol_weight_only)
    CSV.write(joinpath(input_dir, "bol_binary.csv"), links.bol_binary)
    CSV.write(joinpath(input_dir, "hs_unit_values.csv"), hs_values)
    manifest_path = write_reference_manifest(input_dir)

    output_path = joinpath(dirname(input_dir), REFERENCE_OUTPUT_VERSION * ".jld2")
    if isfile(output_path)
        # This exact file is generated only by the synthetic Step 0. Removing it
        # here guarantees that the fixture cannot pass by reusing a stale matrix.
        rm(output_path; force=true)
    end

    return (
        input_dir = input_dir,
        manifest_path = manifest_path,
        expected_output_path = output_path,
    )
end
