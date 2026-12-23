# ============================================================================
# reference_emrio_builder.jl — Synthetic-only EMRIO construction reference.
#
# This is deliberately a small, inspectable implementation of the construction
# logic documented by Katafuchi et al. (2025), Supplementary Methods S3, S8,
# and S9. It is not the production EMRIO construction system and must never be
# run against licensed inputs. A synthetic-only manifest and overtly fictional
# identifiers are mandatory guards.
# ============================================================================

using CSV
using DataFrames
using Dates
using JLD2
using JSON
using SparseArrays

const REFERENCE_LINK_CATEGORIES = [
    "b2b_revenue_percent",
    "b2b_binary",
    "bol_weight_hs_usd",
    "bol_weight_only",
    "bol_binary",
]

const REFERENCE_METHOD_DOI = "10.1038/s41467-025-66083-2"

const REFERENCE_EXPECTED_FILES = Dict(
    "node_accounts" => "node_accounts.csv",
    "sector_transactions" => "sector_transactions.csv",
    "b2b_revenue_percent" => "b2b_revenue_percent.csv",
    "b2b_binary" => "b2b_binary.csv",
    "bol_weight_hs_usd" => "bol_weight_hs_usd.csv",
    "bol_weight_only" => "bol_weight_only.csv",
    "bol_binary" => "bol_binary.csv",
    "hs_unit_values" => "hs_unit_values.csv",
)

const REFERENCE_ATTRIBUTE_COLUMNS = [
    "FACTSET_ENTITY_ID",
    "SECTOR_CODE",
    "LABEL",
    "DATE",
    "CURRENCY",
    "ISO_COUNTRY",
    "FACTSET_ENTITY_ID_SEGMENT",
    "PROPER_NAME",
    "FACTSET_ENTITY_ID_SEGMENT_SUB",
    "FF_LABOR_EXP_modified_estimated_unconsolidated_cpq",
    "FF_EBIT_OPER_modified_estimated_unconsolidated_cpq",
    "FF_TAX_NON_INC_modified_estimated_unconsolidated_cpq",
    "FF_SUBSIDIES_modified_estimated_unconsolidated_cpq",
    "FF_DEP_AMORT_EXP_modified_estimated_unconsolidated_cpq",
    "FF_VALUE_ADDED_modified_estimated_unconsolidated_cpq",
    "FF_SALES_modified_estimated_unconsolidated_cpq",
    "FF_TOTAL_INTERMEDIATE_DEMAND_modified_estimated_unconsolidated_cpq",
    "FF_IMPORT_modified_estimated_unconsolidated_cpq",
    "FF_DOMESTIC_INTERMEDIATE_DEMAND_modified_estimated_unconsolidated_cpq",
    "ROW_SECTOR_CODE",
    "FACTSET_ENTITY_ID_SEGMENT_SUB_COMMODITY",
    "FF_COMMODITY_SALES_modified_estimated_unconsolidated_cpq",
]

function require_exact_columns(df::AbstractDataFrame, expected, label::AbstractString)
    actual = names(df)
    actual == expected || error(
        "$label schema mismatch. Expected $(join(expected, ", ")); " *
        "found $(join(actual, ", ")).",
    )
end

function reference_manifest_path(data_root::AbstractString, year::Int)
    return joinpath(
        data_root,
        "IO", "EIO", "EMRIO", string(year), "reference_inputs", "manifest.json",
    )
end

function load_reference_manifest(data_root::AbstractString, year::Int)
    path = reference_manifest_path(data_root, year)
    isfile(path) || error("Synthetic Step 0 manifest not found: $path")
    manifest = JSON.parsefile(path)

    get(manifest, "synthetic_only", false) === true || error(
        "Step 0 refused: manifest is not explicitly marked synthetic_only=true.",
    )
    get(manifest, "reference_implementation", false) === true || error(
        "Step 0 refused: manifest is not marked as a reference implementation.",
    )
    Int(manifest["year"]) == year || error(
        "Step 0 year mismatch: manifest=$(manifest["year"]), requested=$year.",
    )
    get(manifest, "schema_version", 0) == 1 || error(
        "Unsupported Step 0 reference schema version.",
    )
    occursin(r"^\d+\.jld2$", string(manifest["output_filename"])) || error(
        "Step 0 output filename must be a numeric JLD2 version.",
    )
    source_method = get(manifest, "source_method", Dict{String,Any}())
    string(get(source_method, "doi", "")) == REFERENCE_METHOD_DOI || error(
        "Step 0 method DOI is missing or unexpected.",
    )

    input_dir = dirname(path)
    files = get(manifest, "files", Dict{String,Any}())
    Set(String.(collect(keys(files)))) == Set(keys(REFERENCE_EXPECTED_FILES)) ||
        error("Step 0 manifest must declare exactly the eight reference input files.")
    all(
        string(files[key]) == filename
        for (key, filename) in REFERENCE_EXPECTED_FILES
    ) || error("Step 0 manifest contains an unexpected source filename.")
    for filename in values(REFERENCE_EXPECTED_FILES)
        candidate = joinpath(input_dir, filename)
        isfile(candidate) || error("Missing Step 0 source file: $candidate")
        filesize(candidate) > 0 || error("Empty Step 0 source file: $candidate")
    end

    parameters = get(manifest, "algorithm_parameters", Dict{String,Any}())
    required_parameters = Set([
        "revenue_percent_divisor",
        "row_export_share",
        "column_import_share",
        "row_rest_of_world_output",
        "column_rest_of_world_output",
        "rest_of_world_internal_transaction",
        "binary_support_prior_multiplier",
        "ras_tolerance",
        "ras_max_iterations",
        "maximum_technical_coefficient_column_sum",
    ])
    required_parameters ⊆ Set(String.(collect(keys(parameters)))) || error(
        "Step 0 manifest is missing an algorithm parameter.",
    )
    Float64(parameters["revenue_percent_divisor"]) > 0.0 ||
        error("Revenue-percent divisor must be positive.")
    Float64(parameters["binary_support_prior_multiplier"]) > 0.0 ||
        error("Binary-support prior multiplier must be positive.")
    Float64(parameters["ras_tolerance"]) > 0.0 ||
        error("RAS tolerance must be positive.")
    Int(parameters["ras_max_iterations"]) > 0 ||
        error("RAS maximum iterations must be positive.")
    for name in ("row_export_share", "column_import_share")
        share = Float64(parameters[name])
        0.0 <= share < 1.0 || error("$name must be in [0, 1).")
    end
    for name in (
        "row_rest_of_world_output",
        "column_rest_of_world_output",
        "rest_of_world_internal_transaction",
    )
        value = Float64(parameters[name])
        isfinite(value) && value > 0.0 || error("$name must be finite and positive.")
    end
    safety_bound = Float64(parameters["maximum_technical_coefficient_column_sum"])
    0.0 < safety_bound < 1.0 || error(
        "Technical-coefficient safety bound must be between zero and one.",
    )
    return manifest, input_dir
end

function read_reference_inputs(input_dir::AbstractString, manifest)
    files = manifest["files"]
    read_named(name) = CSV.read(joinpath(input_dir, string(files[name])), DataFrame)

    nodes = read_named("node_accounts")
    sector_transactions = read_named("sector_transactions")
    b2b_revenue = read_named("b2b_revenue_percent")
    b2b_binary = read_named("b2b_binary")
    bol_value = read_named("bol_weight_hs_usd")
    bol_weight = read_named("bol_weight_only")
    bol_binary = read_named("bol_binary")
    hs_values = read_named("hs_unit_values")

    require_exact_columns(
        nodes,
        vcat(["NODE_INDEX", "NODE_TYPE"], REFERENCE_ATTRIBUTE_COLUMNS),
        "node_accounts.csv",
    )
    require_exact_columns(
        sector_transactions,
        [
            "SUPPLIER_COUNTRY", "SUPPLIER_SECTOR_CODE",
            "CUSTOMER_COUNTRY", "CUSTOMER_SECTOR_CODE",
            "TRANSACTION_VALUE_USD",
        ],
        "sector_transactions.csv",
    )
    require_exact_columns(
        b2b_revenue,
        [
            "RELATIONSHIP_ID", "SUPPLIER_ENTITY_ID", "CUSTOMER_ENTITY_ID",
            "START_DATE", "END_DATE", "REVENUE_PERCENT",
        ],
        "b2b_revenue_percent.csv",
    )
    require_exact_columns(
        b2b_binary,
        [
            "RELATIONSHIP_ID", "SUPPLIER_ENTITY_ID", "CUSTOMER_ENTITY_ID",
            "START_DATE", "END_DATE", "RELATIONSHIP_PRESENT",
        ],
        "b2b_binary.csv",
    )
    require_exact_columns(
        bol_value,
        [
            "BOL_ID", "EXPORTER_ENTITY_ID", "IMPORTER_ENTITY_ID",
            "EXPORTER_COUNTRY", "IMPORTER_COUNTRY", "SHIPMENT_DATE",
            "HS_CODE", "WEIGHT_KG", "TRANSACTION_VALUE_USD",
        ],
        "bol_weight_hs_usd.csv",
    )
    require_exact_columns(
        bol_weight,
        [
            "BOL_ID", "EXPORTER_ENTITY_ID", "IMPORTER_ENTITY_ID",
            "EXPORTER_COUNTRY", "IMPORTER_COUNTRY", "SHIPMENT_DATE",
            "HS_CODE", "WEIGHT_KG",
        ],
        "bol_weight_only.csv",
    )
    require_exact_columns(
        bol_binary,
        [
            "BOL_ID", "EXPORTER_ENTITY_ID", "IMPORTER_ENTITY_ID",
            "EXPORTER_COUNTRY", "IMPORTER_COUNTRY", "SHIPMENT_DATE",
            "RELATIONSHIP_PRESENT",
        ],
        "bol_binary.csv",
    )
    require_exact_columns(
        hs_values,
        ["HS_CODE", "SECTOR_CODE", "UNIT_VALUE_USD_PER_KG"],
        "hs_unit_values.csv",
    )

    return (
        nodes = nodes,
        sector_transactions = sector_transactions,
        b2b_revenue = b2b_revenue,
        b2b_binary = b2b_binary,
        bol_value = bol_value,
        bol_weight = bol_weight,
        bol_binary = bol_binary,
        hs_values = hs_values,
    )
end

function validate_reference_inputs(inputs, year::Int)
    nodes = inputs.nodes
    nrow(nodes) > 0 || error("node_accounts.csv is empty")
    Int.(nodes.NODE_INDEX) == collect(1:nrow(nodes)) || error(
        "NODE_INDEX must be contiguous and preserve matrix order.",
    )
    all(value -> value in ("NOS", "OS"), String.(nodes.NODE_TYPE)) || error(
        "NODE_TYPE must be NOS or OS.",
    )

    synthetic_entity(id) = occursin(r"^SYN\d{4}-E$", string(id))
    synthetic_segment(id) = occursin(r"^SYN\d{4}-E_SEG\d{2}$", string(id))
    synthetic_subsegment(id) =
        occursin(r"^SYN\d{4}-E_SEG\d{2}_SUB\d{2}$", string(id))
    os_entity(id) = occursin(r"^Others-I\d{5}-S$", string(id))
    all(
        synthetic_entity(id) || os_entity(id)
        for id in nodes.FACTSET_ENTITY_ID
    ) || error("Step 0 refused: node accounts contain non-synthetic entity IDs.")
    all(
        startswith(string(name), "Synthetic Company ") || string(name) == "other companies"
        for name in nodes.PROPER_NAME
    ) || error("Step 0 refused: node accounts contain non-synthetic names.")
    all(Dates.year(Date(string(value))) == year for value in nodes.DATE) || error(
        "Node account dates must be in the requested synthetic year.",
    )
    all(string(value) == "USD" for value in nodes.CURRENCY) || error(
        "Node-account currency must be USD.",
    )
    all(startswith(string(value), "Synthetic ") for value in nodes.LABEL) || error(
        "Step 0 refused: node labels are not overtly synthetic.",
    )
    all(
        string(sector) == string(row_sector)
        for (sector, row_sector) in zip(nodes.SECTOR_CODE, nodes.ROW_SECTOR_CODE)
    ) || error("SECTOR_CODE and ROW_SECTOR_CODE must agree.")
    all(
        if string(node_type) == "NOS"
            synthetic_entity(entity) &&
            synthetic_segment(segment) &&
            synthetic_subsegment(subsegment) &&
            string(commodity) == string(subsegment) * "_COM"
        else
            os_entity(entity) &&
            string(segment) == string(entity) &&
            string(subsegment) == string(entity) &&
            string(commodity) == string(entity) * "_COM"
        end
        for (node_type, entity, segment, subsegment, commodity) in zip(
            nodes.NODE_TYPE,
            nodes.FACTSET_ENTITY_ID,
            nodes.FACTSET_ENTITY_ID_SEGMENT,
            nodes.FACTSET_ENTITY_ID_SEGMENT_SUB,
            nodes.FACTSET_ENTITY_ID_SEGMENT_SUB_COMMODITY,
        )
    ) || error("Step 0 refused: node accounts contain non-synthetic nested IDs.")
    node_keys = [
        (
            string(row.ISO_COUNTRY),
            string(row.FACTSET_ENTITY_ID_SEGMENT_SUB),
        )
        for row in eachrow(nodes)
    ]
    length(unique(node_keys)) == length(node_keys) || error(
        "Country/subsegment node keys must be unique.",
    )

    node_numeric_columns = [
        :FF_LABOR_EXP_modified_estimated_unconsolidated_cpq,
        :FF_EBIT_OPER_modified_estimated_unconsolidated_cpq,
        :FF_TAX_NON_INC_modified_estimated_unconsolidated_cpq,
        :FF_SUBSIDIES_modified_estimated_unconsolidated_cpq,
        :FF_DEP_AMORT_EXP_modified_estimated_unconsolidated_cpq,
        :FF_VALUE_ADDED_modified_estimated_unconsolidated_cpq,
        :FF_SALES_modified_estimated_unconsolidated_cpq,
        :FF_TOTAL_INTERMEDIATE_DEMAND_modified_estimated_unconsolidated_cpq,
        :FF_IMPORT_modified_estimated_unconsolidated_cpq,
        :FF_DOMESTIC_INTERMEDIATE_DEMAND_modified_estimated_unconsolidated_cpq,
        :FF_COMMODITY_SALES_modified_estimated_unconsolidated_cpq,
    ]
    for column in node_numeric_columns
        values = Float64.(nodes[!, column])
        all(isfinite, values) && all(values .>= 0.0) || error(
            "Node-account column $column must be finite and nonnegative.",
        )
    end
    all(
        Float64.(nodes.FF_SALES_modified_estimated_unconsolidated_cpq) .> 0.0,
    ) || error("Every node must have positive output.")

    node_groups = Set(
        (string(row.ISO_COUNTRY), string(row.SECTOR_CODE))
        for row in eachrow(nodes)
    )
    for group in groupby(nodes, [:ISO_COUNTRY, :SECTOR_CODE])
        count(value -> string(value) == "OS", group.NODE_TYPE) == 1 || error(
            "Every country-sector group must contain exactly one OS node.",
        )
    end
    sector_keys = [
        (
            string(row.SUPPLIER_COUNTRY),
            string(row.SUPPLIER_SECTOR_CODE),
            string(row.CUSTOMER_COUNTRY),
            string(row.CUSTOMER_SECTOR_CODE),
        )
        for row in eachrow(inputs.sector_transactions)
    ]
    length(unique(sector_keys)) == length(sector_keys) || error(
        "Sector transactions contain duplicate blocks.",
    )
    expected_sector_keys = Set(
        (supplier[1], supplier[2], customer[1], customer[2])
        for supplier in node_groups
        for customer in node_groups
    )
    Set(sector_keys) == expected_sector_keys || error(
        "Sector transactions must cover every country-sector block exactly once.",
    )

    for table in (inputs.b2b_revenue, inputs.b2b_binary)
        all(synthetic_entity, table.SUPPLIER_ENTITY_ID) || error(
            "B2B source contains a non-synthetic supplier ID.",
        )
        all(synthetic_entity, table.CUSTOMER_ENTITY_ID) || error(
            "B2B source contains a non-synthetic customer ID.",
        )
        all(
            string(supplier) != string(customer)
            for (supplier, customer) in zip(
                table.SUPPLIER_ENTITY_ID,
                table.CUSTOMER_ENTITY_ID,
            )
        ) || error("B2B self-links are not allowed.")
        all(
            Dates.year(Date(string(start_date))) == year &&
            Dates.year(Date(string(end_date))) == year &&
            Date(string(start_date)) <= Date(string(end_date))
            for (start_date, end_date) in zip(table.START_DATE, table.END_DATE)
        ) || error("B2B dates must form an ordered interval within the requested year.")
    end
    for table in (inputs.bol_value, inputs.bol_weight, inputs.bol_binary)
        all(synthetic_entity, table.EXPORTER_ENTITY_ID) || error(
            "BoL source contains a non-synthetic exporter ID.",
        )
        all(synthetic_entity, table.IMPORTER_ENTITY_ID) || error(
            "BoL source contains a non-synthetic importer ID.",
        )
        all(
            string(exporter) != string(importer)
            for (exporter, importer) in zip(
                table.EXPORTER_COUNTRY,
                table.IMPORTER_COUNTRY,
            )
        ) || error("BoL records must be international in this reference fixture.")
        all(
            Dates.year(Date(string(value))) == year
            for value in table.SHIPMENT_DATE
        ) || error("BoL shipment dates must be in the requested year.")
    end

    for (table, identifier_column) in (
        (inputs.b2b_revenue, :RELATIONSHIP_ID),
        (inputs.b2b_binary, :RELATIONSHIP_ID),
        (inputs.bol_value, :BOL_ID),
        (inputs.bol_weight, :BOL_ID),
        (inputs.bol_binary, :BOL_ID),
    )
        identifiers = String.(table[!, identifier_column])
        all(value -> startswith(value, "SYN-"), identifiers) || error(
            "Step 0 refused: relationship identifiers are not overtly synthetic.",
        )
        length(unique(identifiers)) == length(identifiers) || error(
            "Relationship identifiers must be unique within each source file.",
        )
    end

    all(Float64.(inputs.b2b_revenue.REVENUE_PERCENT) .> 0.0) || error(
        "Revenue percentages must be positive.",
    )
    all(Float64.(inputs.b2b_revenue.REVENUE_PERCENT) .<= 100.0) || error(
        "Revenue percentages must not exceed 100.",
    )
    all(Int.(inputs.b2b_binary.RELATIONSHIP_PRESENT) .== 1) || error(
        "B2B binary records must have RELATIONSHIP_PRESENT=1.",
    )
    all(Int.(inputs.bol_binary.RELATIONSHIP_PRESENT) .== 1) || error(
        "BoL binary records must have RELATIONSHIP_PRESENT=1.",
    )

    for values in (
        inputs.sector_transactions.TRANSACTION_VALUE_USD,
        inputs.bol_value.WEIGHT_KG,
        inputs.bol_value.TRANSACTION_VALUE_USD,
        inputs.bol_weight.WEIGHT_KG,
        inputs.hs_values.UNIT_VALUE_USD_PER_KG,
    )
        all(value -> isfinite(Float64(value)) && Float64(value) > 0.0, values) ||
            error("Reference monetary and physical values must be finite and positive.")
    end
    hs_codes = String.(inputs.hs_values.HS_CODE)
    length(unique(hs_codes)) == length(hs_codes) || error("Duplicate HS_CODE.")
    all(value -> occursin(r"^SYNHS\d{2}$", value), hs_codes) || error(
        "Step 0 refused: HS codes are not overtly synthetic.",
    )
    all(
        sector -> any(group -> group[2] == string(sector), node_groups),
        inputs.hs_values.SECTOR_CODE,
    ) || error("HS concordance contains an unknown sector.")
    return nothing
end

function sector_transaction_lookup(sector_transactions::DataFrame)
    lookup = Dict{NTuple{4,String},Float64}()
    for row in eachrow(sector_transactions)
        key = (
            string(row.SUPPLIER_COUNTRY),
            string(row.SUPPLIER_SECTOR_CODE),
            string(row.CUSTOMER_COUNTRY),
            string(row.CUSTOMER_SECTOR_CODE),
        )
        haskey(lookup, key) && error("Duplicate sector transaction key: $key")
        lookup[key] = Float64(row.TRANSACTION_VALUE_USD)
    end
    return lookup
end

function company_node_indices(
    nodes::DataFrame,
    entity_id::AbstractString;
    country::Union{Nothing,AbstractString}=nothing,
    sector::Union{Nothing,AbstractString}=nothing,
)
    mask = String.(nodes.FACTSET_ENTITY_ID) .== entity_id
    if country !== nothing
        mask = mask .& (String.(nodes.ISO_COUNTRY) .== country)
    end
    if sector !== nothing
        mask = mask .& (String.(nodes.SECTOR_CODE) .== sector)
    end
    indices = findall(mask)
    isempty(indices) && error(
        "No node-account match for entity=$entity_id country=$country sector=$sector",
    )
    all(String.(nodes[indices, :NODE_TYPE]) .== "NOS") || error(
        "Firm link unexpectedly resolved to an OS node.",
    )
    return indices
end

function expanded_pair_weights(
    supplier_indices,
    customer_indices,
    nodes::DataFrame,
    output::Vector{Float64},
    sector_lookup,
)
    pairs = Tuple{Int,Int}[]
    weights = Float64[]
    for supplier in supplier_indices
        for customer in customer_indices
            key = (
                string(nodes[supplier, :ISO_COUNTRY]),
                string(nodes[supplier, :SECTOR_CODE]),
                string(nodes[customer, :ISO_COUNTRY]),
                string(nodes[customer, :SECTOR_CODE]),
            )
            sector_value = get(sector_lookup, key, 0.0)
            sector_value > 0.0 || continue
            push!(pairs, (supplier, customer))
            push!(weights, sector_value * output[supplier] * output[customer])
        end
    end
    isempty(pairs) && error("A link does not map to any positive sector transaction.")
    total_weight = sum(weights)
    total_weight > 0.0 || error("Expanded link weights are zero.")
    return pairs, weights ./ total_weight
end

function add_numeric_relationship!(
    amounts::Dict{Tuple{Int,Int},Float64},
    categories::Dict{Tuple{Int,Int},String},
    supplier_indices,
    customer_indices,
    amount::Float64,
    category::String,
    nodes,
    output,
    sector_lookup,
)
    amount > 0.0 || error("Numeric link amount must be positive for $category.")
    pairs, weights = expanded_pair_weights(
        supplier_indices,
        customer_indices,
        nodes,
        output,
        sector_lookup,
    )
    for (pair, weight) in zip(pairs, weights)
        haskey(categories, pair) && error(
            "Overlapping numeric link categories for expanded pair $pair.",
        )
        amounts[pair] = amount * weight
        categories[pair] = category
    end
    return nothing
end

function add_binary_relationship!(
    categories::Dict{Tuple{Int,Int},String},
    numeric_categories::Dict{Tuple{Int,Int},String},
    supplier_indices,
    customer_indices,
    category::String,
)
    for supplier in supplier_indices
        for customer in customer_indices
            pair = (supplier, customer)
            # Published source precedence is implemented cell by cell: a
            # monetary observation wins and the binary observation contributes
            # no additional value or support for that same cell.
            haskey(numeric_categories, pair) && continue
            haskey(categories, pair) && error(
                "Overlapping binary link categories for expanded pair $pair.",
            )
            categories[pair] = category
        end
    end
    return nothing
end

function prepare_link_constraints(inputs, manifest, sector_lookup)
    nodes = inputs.nodes
    output = Float64.(
        nodes.FF_SALES_modified_estimated_unconsolidated_cpq,
    )
    numeric_amounts = Dict{Tuple{Int,Int},Float64}()
    numeric_categories = Dict{Tuple{Int,Int},String}()
    binary_categories = Dict{Tuple{Int,Int},String}()

    divisor = Float64(manifest["algorithm_parameters"]["revenue_percent_divisor"])
    for row in eachrow(inputs.b2b_revenue)
        supplier_indices = company_node_indices(
            nodes,
            string(row.SUPPLIER_ENTITY_ID),
        )
        customer_indices = company_node_indices(
            nodes,
            string(row.CUSTOMER_ENTITY_ID),
        )
        supplier_country = unique(String.(nodes[supplier_indices, :ISO_COUNTRY]))
        customer_country = unique(String.(nodes[customer_indices, :ISO_COUNTRY]))
        supplier_country == customer_country || error(
            "B2B reference records must be domestic; use BoL for international links.",
        )
        company_sales = sum(output[supplier_indices])
        amount = company_sales * Float64(row.REVENUE_PERCENT) / divisor
        add_numeric_relationship!(
            numeric_amounts,
            numeric_categories,
            supplier_indices,
            customer_indices,
            amount,
            "b2b_revenue_percent",
            nodes,
            output,
            sector_lookup,
        )
    end

    hs_to_sector = Dict(
        string(row.HS_CODE) => string(row.SECTOR_CODE)
        for row in eachrow(inputs.hs_values)
    )
    hs_to_unit_value = Dict(
        string(row.HS_CODE) => Float64(row.UNIT_VALUE_USD_PER_KG)
        for row in eachrow(inputs.hs_values)
    )
    length(hs_to_sector) == nrow(inputs.hs_values) || error("Duplicate HS_CODE.")

    for row in eachrow(inputs.bol_value)
        hs_code = string(row.HS_CODE)
        haskey(hs_to_sector, hs_code) || error("Unknown HS code: $hs_code")
        supplier_indices = company_node_indices(
            nodes,
            string(row.EXPORTER_ENTITY_ID);
            country=string(row.EXPORTER_COUNTRY),
            sector=hs_to_sector[hs_code],
        )
        customer_indices = company_node_indices(
            nodes,
            string(row.IMPORTER_ENTITY_ID);
            country=string(row.IMPORTER_COUNTRY),
        )
        add_numeric_relationship!(
            numeric_amounts,
            numeric_categories,
            supplier_indices,
            customer_indices,
            Float64(row.TRANSACTION_VALUE_USD),
            "bol_weight_hs_usd",
            nodes,
            output,
            sector_lookup,
        )
    end

    for row in eachrow(inputs.bol_weight)
        hs_code = string(row.HS_CODE)
        haskey(hs_to_sector, hs_code) || error("Unknown HS code: $hs_code")
        supplier_indices = company_node_indices(
            nodes,
            string(row.EXPORTER_ENTITY_ID);
            country=string(row.EXPORTER_COUNTRY),
            sector=hs_to_sector[hs_code],
        )
        customer_indices = company_node_indices(
            nodes,
            string(row.IMPORTER_ENTITY_ID);
            country=string(row.IMPORTER_COUNTRY),
        )
        amount = Float64(row.WEIGHT_KG) * hs_to_unit_value[hs_code]
        add_numeric_relationship!(
            numeric_amounts,
            numeric_categories,
            supplier_indices,
            customer_indices,
            amount,
            "bol_weight_only",
            nodes,
            output,
            sector_lookup,
        )
    end

    for row in eachrow(inputs.b2b_binary)
        supplier_indices = company_node_indices(
            nodes,
            string(row.SUPPLIER_ENTITY_ID),
        )
        customer_indices = company_node_indices(
            nodes,
            string(row.CUSTOMER_ENTITY_ID),
        )
        add_binary_relationship!(
            binary_categories,
            numeric_categories,
            supplier_indices,
            customer_indices,
            "b2b_binary",
        )
    end

    for row in eachrow(inputs.bol_binary)
        supplier_indices = company_node_indices(
            nodes,
            string(row.EXPORTER_ENTITY_ID);
            country=string(row.EXPORTER_COUNTRY),
        )
        customer_indices = company_node_indices(
            nodes,
            string(row.IMPORTER_ENTITY_ID);
            country=string(row.IMPORTER_COUNTRY),
        )
        add_binary_relationship!(
            binary_categories,
            numeric_categories,
            supplier_indices,
            customer_indices,
            "bol_binary",
        )
    end

    return (
        numeric_amounts = numeric_amounts,
        numeric_categories = numeric_categories,
        binary_categories = binary_categories,
    )
end

function ras_balance(
    prior::Matrix{Float64},
    row_targets::Vector{Float64},
    column_targets::Vector{Float64};
    tolerance::Float64,
    max_iterations::Int,
)
    total = sum(row_targets)
    abs(total - sum(column_targets)) <= tolerance * max(total, 1.0) || error(
        "RAS row and column totals differ.",
    )
    total <= tolerance && return zeros(size(prior)), 0, 0.0

    result = copy(prior)
    for row in eachindex(row_targets)
        row_targets[row] <= tolerance && (result[row, :] .= 0.0)
    end
    for column in eachindex(column_targets)
        column_targets[column] <= tolerance && (result[:, column] .= 0.0)
    end

    scale = max(total, 1.0)
    for iteration in 1:max_iterations
        for row in eachindex(row_targets)
            target = row_targets[row]
            target <= tolerance && continue
            current = sum(result[row, :])
            current > 0.0 || error("RAS support has an empty positive-target row.")
            result[row, :] .*= target / current
        end
        for column in eachindex(column_targets)
            target = column_targets[column]
            target <= tolerance && continue
            current = sum(result[:, column])
            current > 0.0 || error("RAS support has an empty positive-target column.")
            result[:, column] .*= target / current
        end

        row_error = maximum(abs.(vec(sum(result, dims=2)) .- row_targets))
        column_error = maximum(abs.(vec(sum(result, dims=1)) .- column_targets))
        error_value = max(row_error, column_error)
        error_value <= tolerance * scale && return result, iteration, error_value
    end
    error("RAS failed to converge after $max_iterations iterations.")
end

function node_groups(nodes::DataFrame)
    groups = Dict{Tuple{String,String},Vector{Int}}()
    for index in 1:nrow(nodes)
        key = (
            string(nodes[index, :ISO_COUNTRY]),
            string(nodes[index, :SECTOR_CODE]),
        )
        push!(get!(groups, key, Int[]), index)
    end
    return groups
end

function disaggregate_sector_transactions(inputs, manifest, constraints)
    nodes = inputs.nodes
    output = Float64.(
        nodes.FF_SALES_modified_estimated_unconsolidated_cpq,
    )
    groups = node_groups(nodes)
    tolerance = Float64(manifest["algorithm_parameters"]["ras_tolerance"])
    max_iterations = Int(manifest["algorithm_parameters"]["ras_max_iterations"])
    binary_multiplier = Float64(
        manifest["algorithm_parameters"]["binary_support_prior_multiplier"],
    )

    matrix_rows = Int[]
    matrix_columns = Int[]
    matrix_values = Float64[]
    binary_totals = Dict(category => 0.0 for category in REFERENCE_LINK_CATEGORIES)
    maximum_block_error = 0.0
    maximum_row_error = 0.0
    maximum_column_error = 0.0
    maximum_ras_iterations = 0

    for sector_row in eachrow(inputs.sector_transactions)
        supplier_key = (
            string(sector_row.SUPPLIER_COUNTRY),
            string(sector_row.SUPPLIER_SECTOR_CODE),
        )
        customer_key = (
            string(sector_row.CUSTOMER_COUNTRY),
            string(sector_row.CUSTOMER_SECTOR_CODE),
        )
        haskey(groups, supplier_key) || error("Missing supplier node group: $supplier_key")
        haskey(groups, customer_key) || error("Missing customer node group: $customer_key")
        supplier_indices = groups[supplier_key]
        customer_indices = groups[customer_key]
        target = Float64(sector_row.TRANSACTION_VALUE_USD)

        supplier_output = output[supplier_indices]
        row_margins = target .* supplier_output ./ sum(supplier_output)
        customer_measure_column = supplier_key[1] == customer_key[1] ?
            :FF_DOMESTIC_INTERMEDIATE_DEMAND_modified_estimated_unconsolidated_cpq :
            :FF_IMPORT_modified_estimated_unconsolidated_cpq
        customer_measure = Float64.(nodes[customer_indices, customer_measure_column])
        sum(customer_measure) > 0.0 || error("Non-positive customer allocation measure.")
        column_margins = target .* customer_measure ./ sum(customer_measure)

        direct = zeros(Float64, length(supplier_indices), length(customer_indices))
        for (local_row, supplier) in enumerate(supplier_indices)
            for (local_column, customer) in enumerate(customer_indices)
                direct[local_row, local_column] = get(
                    constraints.numeric_amounts,
                    (supplier, customer),
                    0.0,
                )
            end
        end

        direct_rows = vec(sum(direct, dims=2))
        direct_columns = vec(sum(direct, dims=1))
        minimum(row_margins .- direct_rows) >= -tolerance || error(
            "Numeric links exceed a supplier-node margin in block " *
            "$(supplier_key) → $(customer_key).",
        )
        minimum(column_margins .- direct_columns) >= -tolerance || error(
            "Numeric links exceed a customer-node margin in block " *
            "$(supplier_key) → $(customer_key).",
        )
        residual_rows = max.(row_margins .- direct_rows, 0.0)
        residual_columns = max.(column_margins .- direct_columns, 0.0)

        prior = zeros(Float64, size(direct))
        for (local_row, supplier) in enumerate(supplier_indices)
            for (local_column, customer) in enumerate(customer_indices)
                pair = (supplier, customer)
                is_binary = haskey(constraints.binary_categories, pair)
                is_os_residual =
                    string(nodes[supplier, :NODE_TYPE]) == "OS" ||
                    string(nodes[customer, :NODE_TYPE]) == "OS"
                if is_binary || is_os_residual
                    base_weight = residual_rows[local_row] * residual_columns[local_column]
                    prior[local_row, local_column] = max(base_weight, eps(Float64)) *
                        (is_binary ? binary_multiplier : 1.0)
                end
            end
        end

        residual, iterations, _ = ras_balance(
            prior,
            residual_rows,
            residual_columns;
            tolerance=tolerance,
            max_iterations=max_iterations,
        )
        maximum_ras_iterations = max(maximum_ras_iterations, iterations)
        block = direct .+ residual

        block_row_error = maximum(abs.(vec(sum(block, dims=2)) .- row_margins))
        block_column_error = maximum(abs.(vec(sum(block, dims=1)) .- column_margins))
        block_total_error = abs(sum(block) - target)
        maximum_row_error = max(maximum_row_error, block_row_error)
        maximum_column_error = max(maximum_column_error, block_column_error)
        maximum_block_error = max(maximum_block_error, block_total_error)

        for (local_row, supplier) in enumerate(supplier_indices)
            for (local_column, customer) in enumerate(customer_indices)
                value = block[local_row, local_column]
                value <= 0.0 && continue
                push!(matrix_rows, supplier)
                push!(matrix_columns, customer)
                push!(matrix_values, value)
                pair = (supplier, customer)
                if haskey(constraints.binary_categories, pair)
                    category = constraints.binary_categories[pair]
                    binary_totals[category] += value
                end
            end
        end
    end

    T = sparse(
        matrix_rows,
        matrix_columns,
        matrix_values,
        nrow(nodes),
        nrow(nodes),
    )
    return (
        T = T,
        binary_totals = binary_totals,
        maximum_block_error = maximum_block_error,
        maximum_row_error = maximum_row_error,
        maximum_column_error = maximum_column_error,
        maximum_ras_iterations = maximum_ras_iterations,
    )
end

function build_reference_attributes(nodes::DataFrame)
    attributes = select(nodes, Symbol.(REFERENCE_ATTRIBUTE_COLUMNS))
    attributes[!, :DATE] = Date.(string.(attributes.DATE))
    att_q = copy(attributes)
    att_q[!, :ROW_NUM] = collect(1:nrow(att_q))
    att_qd = copy(attributes)
    att_qd[!, :COL_NUM] = collect(1:nrow(att_qd))

    countries = unique(String.(nodes.ISO_COUNTRY))
    r_rows = NamedTuple[]
    s_rows = NamedTuple[]
    for country in countries
        indices = findall(String.(nodes.ISO_COUNTRY) .== country)
        indices == collect(first(indices):last(indices)) || error(
            "Node accounts for $country must be contiguous.",
        )
        sector_count = length(unique(String.(nodes[indices, :SECTOR_CODE])))
        push!(r_rows, (
            ISO_COUNTRY_r = country,
            NUM_i = sector_count,
            NUM_q = length(indices),
            LOC_q_b = first(indices),
            LOC_q_e = last(indices),
            IO_TYPE_r = "IOT",
        ))
        push!(s_rows, (
            ISO_COUNTRY_s = country,
            NUM_j = sector_count,
            NUM_qd = length(indices),
            LOC_qd_b = first(indices),
            LOC_qd_e = last(indices),
            IO_TYPE_s = "IOT",
        ))
    end
    att_r = DataFrame(r_rows)
    att_s = DataFrame(s_rows)

    rs_rows = NamedTuple[]
    for r in eachrow(att_r)
        for s in eachrow(att_s)
            push!(rs_rows, (
                ISO_COUNTRY_r = r.ISO_COUNTRY_r,
                NUM_i = r.NUM_i,
                NUM_q = r.NUM_q,
                LOC_q_b = r.LOC_q_b,
                LOC_q_e = r.LOC_q_e,
                IO_TYPE_r = r.IO_TYPE_r,
                ISO_COUNTRY_s = s.ISO_COUNTRY_s,
                NUM_j = s.NUM_j,
                NUM_qd = s.NUM_qd,
                LOC_qd_b = s.LOC_qd_b,
                LOC_qd_e = s.LOC_qd_e,
                IO_TYPE_s = s.IO_TYPE_s,
            ))
        end
    end
    return (
        att_q = att_q,
        att_qd = att_qd,
        att_r = att_r,
        att_s = att_s,
        att_rs = DataFrame(rs_rows),
    )
end

function category_audit_table(inputs, constraints, disaggregation)
    record_counts = Dict(
        "b2b_revenue_percent" => nrow(inputs.b2b_revenue),
        "b2b_binary" => nrow(inputs.b2b_binary),
        "bol_weight_hs_usd" => nrow(inputs.bol_value),
        "bol_weight_only" => nrow(inputs.bol_weight),
        "bol_binary" => nrow(inputs.bol_binary),
    )
    rows = NamedTuple[]
    for category in REFERENCE_LINK_CATEGORIES
        is_numeric = category in (
            "b2b_revenue_percent",
            "bol_weight_hs_usd",
            "bol_weight_only",
        )
        category_map = is_numeric ?
            constraints.numeric_categories : constraints.binary_categories
        expanded_pairs = count(value -> value == category, values(category_map))
        allocated_value = if is_numeric
            sum(
                amount
                for (pair, amount) in constraints.numeric_amounts
                if constraints.numeric_categories[pair] == category
            )
        else
            disaggregation.binary_totals[category]
        end
        push!(rows, (
            CATEGORY = category,
            RECORD_COUNT = record_counts[category],
            EXPANDED_PAIR_COUNT = expanded_pairs,
            ALLOCATED_VALUE_USD = allocated_value,
            ALLOCATION_MODE = is_numeric ? "fixed_numeric_seed" : "binary_support_ras",
        ))
    end
    return DataFrame(rows)
end

function assemble_reference_emrio(inputs, manifest)
    sector_lookup = sector_transaction_lookup(inputs.sector_transactions)
    constraints = prepare_link_constraints(inputs, manifest, sector_lookup)
    disaggregation = disaggregate_sector_transactions(inputs, manifest, constraints)
    nodes = inputs.nodes
    output = Float64.(
        nodes.FF_SALES_modified_estimated_unconsolidated_cpq,
    )
    n = length(output)
    T = disaggregation.T

    parameters = manifest["algorithm_parameters"]
    exports_to_row = Float64(parameters["row_export_share"]) .* output
    imports_from_row = Float64(parameters["column_import_share"]) .* output
    T_q_RoWd = sparse(
        collect(1:n),
        ones(Int, n),
        exports_to_row,
        n,
        1,
    )
    T_RoW_qd = reshape(imports_from_row, 1, n)
    xRoW = Float64(parameters["row_rest_of_world_output"])
    xRoWd = Float64(parameters["column_rest_of_world_output"])
    T_RoW_RoWd = Float64(parameters["rest_of_world_internal_transaction"])

    tracked_row_use = vec(sum(T, dims=2)) .+ exports_to_row
    tracked_column_use = vec(sum(T, dims=1)) .+ imports_from_row
    final_demand = output .- tracked_row_use
    value_added = output .- tracked_column_use
    minimum(final_demand) > 0.0 || error("Step 0 produced non-positive final demand.")
    minimum(value_added) > 0.0 || error("Step 0 produced non-positive value added.")

    row_final_demand = xRoW - sum(imports_from_row) - T_RoW_RoWd
    row_value_added = xRoWd - sum(exports_to_row) - T_RoW_RoWd
    row_final_demand > 0.0 || error("Step 0 produced non-positive RoW final demand.")
    row_value_added > 0.0 || error("Step 0 produced non-positive RoW value added.")

    full_T = [T T_q_RoWd; T_RoW_qd T_RoW_RoWd]
    full_output_columns = vcat(output, xRoWd)
    A = full_T .* transpose(1.0 ./ full_output_columns)
    maximum_column_sum = maximum(vec(sum(A, dims=1)))
    safety_bound = Float64(parameters["maximum_technical_coefficient_column_sum"])
    maximum_column_sum < safety_bound || error(
        "Step 0 technical-coefficient column sum exceeds the declared safety bound.",
    )
    minimum(nonzeros(sparse(full_T))) >= 0.0 || error(
        "Step 0 produced a negative transaction.",
    )

    attributes = build_reference_attributes(nodes)
    emrio_yq_matrix = sparse(
        hcat(0.50 .* final_demand, 0.30 .* final_demand, 0.20 .* final_demand),
    )
    nt_EMRIO = (
        EMRIO_T = sparse(T),
        T_q_RoWd = sparse(T_q_RoWd),
        T_RoW_qd = T_RoW_qd,
        T_RoW_RoWd = T_RoW_RoWd,
        EMRIO_xq = sparsevec(output),
        EMRIO_xqd = sparse(reshape(output, 1, n)),
        xRoW = xRoW,
        xRoWd = xRoWd,
        EMRIO_wqd = sparse(reshape(value_added, 1, n)),
        EMRIO_yq = sparse(reshape(final_demand, n, 1)),
        EMRIO_yq_matrix = emrio_yq_matrix,
        wRoWd = row_value_added,
        yRoW = row_final_demand,
        y_RoW_q = spzeros(Float64, n, 1),
        att_q = attributes.att_q,
        att_qd = attributes.att_qd,
        att_r = attributes.att_r,
        att_rs = attributes.att_rs,
        att_s = attributes.att_s,
    )

    category_audit = category_audit_table(inputs, constraints, disaggregation)
    all(category_audit.RECORD_COUNT .> 0) || error("A link category has no records.")
    all(category_audit.EXPANDED_PAIR_COUNT .> 0) || error(
        "A link category has no expanded node pairs.",
    )
    all(category_audit.ALLOCATED_VALUE_USD .> 0.0) || error(
        "A link category made no positive contribution to the matrix.",
    )
    reference_build_audit = (
        synthetic_only = true,
        reference_implementation = true,
        source_schema_version = Int(manifest["schema_version"]),
        source_method_doi = string(manifest["source_method"]["doi"]),
        algorithm = "fixed numeric seeds + binary support + NOS/OS constrained RAS",
        node_count = n,
        sector_block_count = nrow(inputs.sector_transactions),
        sector_transaction_total = sum(
            Float64.(inputs.sector_transactions.TRANSACTION_VALUE_USD),
        ),
        matrix_transaction_total = sum(T),
        maximum_sector_block_residual = disaggregation.maximum_block_error,
        maximum_row_margin_residual = disaggregation.maximum_row_error,
        maximum_column_margin_residual = disaggregation.maximum_column_error,
        maximum_ras_iterations = disaggregation.maximum_ras_iterations,
        maximum_technical_coefficient_column_sum = maximum_column_sum,
        category_audit = category_audit,
    )
    return nt_EMRIO, reference_build_audit
end

"""
    build_reference_emrio(data_root, year)

Read the explicitly synthetic raw construction package, assemble a balanced
`nt_EMRIO`, and write the numeric-version JLD2 expected by Steps 1–5. The
function refuses to run without the synthetic-only manifest and identity
guards. It is a demonstrative reference implementation, not a production data
builder.
"""
function build_reference_emrio(data_root::AbstractString, year::Int)
    manifest, input_dir = load_reference_manifest(data_root, year)
    inputs = read_reference_inputs(input_dir, manifest)
    validate_reference_inputs(inputs, year)
    nt_EMRIO, reference_build_audit = assemble_reference_emrio(inputs, manifest)

    output_dir = dirname(input_dir)
    output_path = joinpath(output_dir, string(manifest["output_filename"]))
    temporary_path, temporary_io = mktemp(output_dir)
    close(temporary_io)
    try
        @save temporary_path nt_EMRIO reference_build_audit
        mv(temporary_path, output_path; force=true)
    finally
        isfile(temporary_path) && rm(temporary_path; force=true)
    end
    return output_path, reference_build_audit
end
