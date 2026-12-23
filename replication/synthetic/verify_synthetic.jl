#!/usr/bin/env julia

# End-to-end verifier for the public synthetic fixture.
#
# This script intentionally checks mathematical and cross-file invariants, not
# paper values. It contains no licensed data or expected values derived from it.

using CSV
using DataFrames
using JLD2
using JSON
using LinearAlgebra
using SparseArrays
using XLSX

include(joinpath(@__DIR__, "..", "lib", "reference_emrio_builder.jl"))

const SYNTHETIC_ROOT = abspath(get(
    ENV,
    "SCOPE3_SYNTHETIC_OUTPUT_ROOT",
    joinpath(@__DIR__, "generated"),
))
const SYNTHETIC_BASE_PATH = abspath(get(
    ENV,
    "SCOPE3_BASE_PATH",
    joinpath(SYNTHETIC_ROOT, "base_path"),
))
const SYNTHETIC_DATA_ROOT = abspath(get(
    ENV,
    "SCOPE3_DATA_ROOT",
    joinpath(SYNTHETIC_ROOT, "data_root"),
))
const SYNTHETIC_OUTPUT_PATH = abspath(get(
    ENV,
    "SCOPE3_OUTPUT_PATH",
    joinpath(SYNTHETIC_ROOT, "output"),
))
const SYNTHETIC_CHECKPOINT_PATH = abspath(get(
    ENV,
    "SCOPE3_CHECKPOINT_PATH",
    joinpath(SYNTHETIC_ROOT, "checkpoints"),
))
const VERIFY_YEAR = 2015
const VERIFY_TAG = "20240406"
const VERIFY_COUNTRIES = ["USA", "JPN", "DEU"]
const FAILURES = String[]
const PASSED = Ref(0)

function report_check(label::AbstractString, condition::Bool, detail::AbstractString="")
    marker = condition ? "PASS" : "FAIL"
    suffix = isempty(detail) ? "" : " — " * detail
    println("  [", marker, "] ", label, suffix)
    if condition
        PASSED[] += 1
    else
        push!(FAILURES, string(label, suffix))
    end
    return condition
end

function report_exception(label::AbstractString, err)
    detail = sprint(showerror, err)
    report_check(label, false, detail)
end

function section(title::AbstractString)
    println()
    println(title)
    println("-" ^ length(title))
end

function relative_file_inventory(root::AbstractString)
    isdir(root) || return String[]
    files = String[]
    for (directory, _, names_in_dir) in walkdir(root)
        for name in names_in_dir
            push!(files, relpath(joinpath(directory, name), root))
        end
    end
    return sort(files)
end

function all_files_nonempty(root::AbstractString, files)
    return all(
        rel -> isfile(joinpath(root, rel)) && filesize(joinpath(root, rel)) > 0,
        files,
    )
end

function numeric_values_are_finite(df::AbstractDataFrame)
    for name in names(df)
        for value in df[!, name]
            if !ismissing(value) && value isa Number && !(value isa Bool)
                isfinite(Float64(value)) || return false
            end
        end
    end
    return true
end

function normalized_integer_code(value)
    if value isa Integer
        return string(value)
    elseif value isa AbstractFloat && isinteger(value)
        return string(Int(value))
    end
    return replace(string(value), r"\.0$" => "")
end

function maximum_absolute(values)
    isempty(values) && return 0.0
    return maximum(abs.(Float64.(values)))
end

const EXPECTED_BASE_FILES = [
    "data/GHG/Edgar/df_EDGAR_CO2.csv",
    "data/GHG/Edgar/df_ipcc_sic.csv",
    "data/GHG/Edgar/df_non_CO2.csv",
    "data/GHG/GHG_CDP/g_CDP.csv",
    "data/GHG/GHG_CDP/g_CDP_S3.csv",
    "data/GHG/GHG_CDP/g_CDP_S3_upstream.csv",
    "data/GHG/GHG_CDP/subr_gS1_CDP.csv",
    "data/GHG/GHG_CDP/subr_gS2_CDP.csv",
    "data/GHG/IEA/IEA_all.csv",
    "data/GHG/IEA/concordance_IEA_SIC.csv",
    "data/GHG/IEA/energy_emission_factor.csv",
    "data/GHG/JPN_METI_2015_gS1.csv",
    "data/GHG/JPN_METI_2015_g_i.csv",
    "data/GHG/US/f_NAISC.xlsx",
    "data/GHG/US/g_EPA_f_2015.csv",
    "data/GHG_related/gistfile1.txt",
    "data/for_app/p_SIC_mod.csv",
    "data/tmp_files/bea_naics_2012_2017_concordance.csv",
    "data/tmp_files/df_SIC_desc.jld2",
]

const EXPECTED_DATA_ROOT_FILES = [
    "FactSet/Financial/ff_sec_entity.txt",
    "FactSet/Shipping/sc_ship_sec_entity.txt",
    "FactSet/Supplychain/ent_scr_sec_entity.txt",
    "IO/EIO/DEIO/DEU/2015/data_20260827.jld2",
    "IO/EIO/DEIO/JPN/2015/data_20260827.jld2",
    "IO/EIO/DEIO/USA/2015/data_20260827.jld2",
    "IO/EIO/EMRIO/2015/20260827.jld2",
    "IO/EIO/EMRIO/2015/reference_inputs/b2b_binary.csv",
    "IO/EIO/EMRIO/2015/reference_inputs/b2b_revenue_percent.csv",
    "IO/EIO/EMRIO/2015/reference_inputs/bol_binary.csv",
    "IO/EIO/EMRIO/2015/reference_inputs/bol_weight_hs_usd.csv",
    "IO/EIO/EMRIO/2015/reference_inputs/bol_weight_only.csv",
    "IO/EIO/EMRIO/2015/reference_inputs/hs_unit_values.csv",
    "IO/EIO/EMRIO/2015/reference_inputs/manifest.json",
    "IO/EIO/EMRIO/2015/reference_inputs/node_accounts.csv",
    "IO/EIO/EMRIO/2015/reference_inputs/sector_transactions.csv",
    "tmp/nt_arranged_base_segment_20260827.jld2",
]

const STEP0_DERIVED_FILES = [
    "IO/EIO/EMRIO/2015/20260827.jld2",
]

const REFERENCE_INPUT_PREFIX =
    "IO/EIO/EMRIO/2015/reference_inputs"

const EXPECTED_REFERENCE_COLUMNS = Dict(
    "node_accounts.csv" => vcat(
        ["NODE_INDEX", "NODE_TYPE"],
        [
            "FACTSET_ENTITY_ID", "SECTOR_CODE", "LABEL", "DATE", "CURRENCY",
            "ISO_COUNTRY", "FACTSET_ENTITY_ID_SEGMENT", "PROPER_NAME",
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
            "ROW_SECTOR_CODE", "FACTSET_ENTITY_ID_SEGMENT_SUB_COMMODITY",
            "FF_COMMODITY_SALES_modified_estimated_unconsolidated_cpq",
        ],
    ),
    "sector_transactions.csv" => [
        "SUPPLIER_COUNTRY", "SUPPLIER_SECTOR_CODE",
        "CUSTOMER_COUNTRY", "CUSTOMER_SECTOR_CODE",
        "TRANSACTION_VALUE_USD",
    ],
    "b2b_revenue_percent.csv" => [
        "RELATIONSHIP_ID", "SUPPLIER_ENTITY_ID", "CUSTOMER_ENTITY_ID",
        "START_DATE", "END_DATE", "REVENUE_PERCENT",
    ],
    "b2b_binary.csv" => [
        "RELATIONSHIP_ID", "SUPPLIER_ENTITY_ID", "CUSTOMER_ENTITY_ID",
        "START_DATE", "END_DATE", "RELATIONSHIP_PRESENT",
    ],
    "bol_weight_hs_usd.csv" => [
        "BOL_ID", "EXPORTER_ENTITY_ID", "IMPORTER_ENTITY_ID",
        "EXPORTER_COUNTRY", "IMPORTER_COUNTRY", "SHIPMENT_DATE",
        "HS_CODE", "WEIGHT_KG", "TRANSACTION_VALUE_USD",
    ],
    "bol_weight_only.csv" => [
        "BOL_ID", "EXPORTER_ENTITY_ID", "IMPORTER_ENTITY_ID",
        "EXPORTER_COUNTRY", "IMPORTER_COUNTRY", "SHIPMENT_DATE",
        "HS_CODE", "WEIGHT_KG",
    ],
    "bol_binary.csv" => [
        "BOL_ID", "EXPORTER_ENTITY_ID", "IMPORTER_ENTITY_ID",
        "EXPORTER_COUNTRY", "IMPORTER_COUNTRY", "SHIPMENT_DATE",
        "RELATIONSHIP_PRESENT",
    ],
    "hs_unit_values.csv" => [
        "HS_CODE", "SECTOR_CODE", "UNIT_VALUE_USD_PER_KG",
    ],
)

const EXPECTED_TABULAR_COLUMNS = Dict(
    "data/GHG/Edgar/df_EDGAR_CO2.csv" =>
        ["ISO_COUNTRY", "IPCC_CODE", "CO2"],
    "data/GHG/Edgar/df_ipcc_sic.csv" =>
        ["IPCC_CODE", "SIC_CODE"],
    "data/GHG/Edgar/df_non_CO2.csv" =>
        ["ISO_COUNTRY", "IPCC_CODE", "non_CO2"],
    "data/GHG/GHG_CDP/g_CDP.csv" =>
        ["account_name", "isin", "accounting_year", "g_S1", "g_S2", "FACTSET_ENTITY_ID"],
    "data/GHG/GHG_CDP/g_CDP_S3.csv" =>
        ["isin", "g_S3_CDP_c", "FACTSET_ENTITY_ID", "accounting_year"],
    "data/GHG/GHG_CDP/g_CDP_S3_upstream.csv" =>
        ["account_name", "isin", "accounting_year", "row", "source", "value", "FACTSET_ENTITY_ID"],
    "data/GHG/GHG_CDP/subr_gS1_CDP.csv" =>
        ["FACTSET_ENTITY_ID", "FISCAL_YEAR", "SUB_COUNTRY_ISO", "g_S1"],
    "data/GHG/GHG_CDP/subr_gS2_CDP.csv" =>
        ["FACTSET_ENTITY_ID", "FISCAL_YEAR", "SUB_COUNTRY_ISO", "g_S2"],
    "data/GHG/IEA/IEA_all.csv" =>
        ["COUNTRY", "PRODUCT", "YEAR", "FLOW", "UNIT", "VALUE"],
    "data/GHG/IEA/concordance_IEA_SIC.csv" =>
        ["FLOW", "FLOW_LONG", "SIC_CODE", "SIC_DESC"],
    "data/GHG/IEA/energy_emission_factor.csv" =>
        ["PRODUCT", "PRODUCT_LONG", "CO2", "CH4_kg", "N2O_kg", "CH4", "N2O",
         "Column8", "Column9", "carbon_contents", "Column11"],
    "data/GHG/JPN_METI_2015_gS1.csv" =>
        ["FACTSET_ENTITY_ID_SEGMENT_SUB", "PROPER_NAME", "SECTOR_CODE", "g_S1"],
    "data/GHG/JPN_METI_2015_g_i.csv" =>
        ["SECTOR_CODE", "SECTOR_CODE_DESC", "x", "B", "CO2", "N2O", "CH4",
         "HFCs", "PFCs", "SF6", "NF3", "GHG6"],
    "data/GHG/US/g_EPA_f_2015.csv" =>
        ["GHGRP_ID", "Facility_name", "FACTSET_ENTITY_ID", "PROPER_NAME",
         "GHG_type", "g_f", "matching_source"],
    "data/for_app/p_SIC_mod.csv" =>
        ["FACTSET_ENTITY_ID_SEGMENT", "FF_SIC_CODE", "PROPER_NAME", "ISO_COUNTRY", "SIC_mod"],
    "data/tmp_files/bea_naics_2012_2017_concordance.csv" =>
        ["BEA", "BEA_DESC", "NAICS_2012", "NAICS_2012_DESC",
         "NAICS_2017", "NAICS_2017_DESC"],
)

function verify_input_inventory_and_schemas()
    section("V0 — Synthetic input inventory and schemas")

    actual_base = relative_file_inventory(SYNTHETIC_BASE_PATH)
    actual_root = relative_file_inventory(SYNTHETIC_DATA_ROOT)
    report_check(
        "base-path inventory is exact",
        actual_base == sort(EXPECTED_BASE_FILES),
        "$(length(actual_base)) files; expected $(length(EXPECTED_BASE_FILES))",
    )
    report_check(
        "DATA_ROOT inventory is exact",
        actual_root == sort(EXPECTED_DATA_ROOT_FILES),
        "$(length(actual_root)) files; expected $(length(EXPECTED_DATA_ROOT_FILES))",
    )
    report_check(
        "all synthetic inputs are non-empty",
        all_files_nonempty(SYNTHETIC_BASE_PATH, EXPECTED_BASE_FILES) &&
        all_files_nonempty(SYNTHETIC_DATA_ROOT, EXPECTED_DATA_ROOT_FILES),
    )

    manifest_path = joinpath(SYNTHETIC_ROOT, "world_manifest.json")
    report_check("world manifest exists", isfile(manifest_path))
    manifest = JSON.parsefile(manifest_path)
    report_check("manifest is explicitly synthetic", get(manifest, "synthetic_only", false) === true)
    report_check(
        "manifest country set",
        Set(String.(manifest["countries"])) == Set(VERIFY_COUNTRIES),
        join(String.(manifest["countries"]), ","),
    )
    schema_contract = JSON.parsefile(joinpath(@__DIR__, "schemas.json"))
    contract_columns = Dict(
        string(entry["path"]) => String.(get(entry, "columns", String[]))
        for entry in schema_contract["tabular_files"]
    )
    reference_contract_columns = Dict(
        string(entry["path"]) => String.(entry["columns"])
        for entry in schema_contract["reference_construction"]["raw_files"]
        if haskey(entry, "columns")
    )
    contract_ok =
        schema_contract["contains_values"] === false &&
        length(schema_contract["tabular_files"]) == length(EXPECTED_BASE_FILES) &&
        all(
            haskey(contract_columns, path) && contract_columns[path] == columns
            for (path, columns) in EXPECTED_TABULAR_COLUMNS
        ) &&
        all(
            haskey(reference_contract_columns, path) &&
            reference_contract_columns[path] == columns
            for (path, columns) in EXPECTED_REFERENCE_COLUMNS
        )
    actual_source_files = sort(setdiff(actual_root, STEP0_DERIVED_FILES))
    report_check(
        "manifest, public schema, and disk inventories agree",
        sort(String.(manifest["base_path_files"])) == actual_base &&
        sort(String.(manifest["data_root_files"])) == actual_root &&
        sort(String.(manifest["data_root_source_files"])) == actual_source_files &&
        sort(String.(manifest["step0_derived_files"])) == STEP0_DERIVED_FILES &&
        get(manifest, "schema_contract_version", 0) == schema_contract["schema_version"] &&
        contract_ok,
    )

    for rel in sort(collect(keys(EXPECTED_TABULAR_COLUMNS)))
        try
            df = CSV.read(joinpath(SYNTHETIC_BASE_PATH, rel), DataFrame)
            report_check(
                "schema $(rel)",
                names(df) == EXPECTED_TABULAR_COLUMNS[rel] && nrow(df) > 0,
                "$(nrow(df)) rows",
            )
        catch err
            report_exception("schema $(rel)", err)
        end
    end

    for rel in EXPECTED_DATA_ROOT_FILES[1:3]
        try
            df = CSV.read(joinpath(SYNTHETIC_DATA_ROOT, rel), DataFrame, delim='|')
            report_check(
                "schema $(rel)",
                names(df) == ["FSYM_ID", "FACTSET_ENTITY_ID"] && nrow(df) > 0,
                "$(nrow(df)) rows",
            )
            ids_ok = all(id -> occursin(r"^SYN\d{4}-E$", string(id)), df.FACTSET_ENTITY_ID)
            report_check("synthetic entity IDs in $(rel)", ids_ok)
        catch err
            report_exception("schema $(rel)", err)
        end
    end

    reference_tables = Dict{String,DataFrame}()
    for filename in sort(collect(keys(EXPECTED_REFERENCE_COLUMNS)))
        try
            path = joinpath(SYNTHETIC_DATA_ROOT, REFERENCE_INPUT_PREFIX, filename)
            df = CSV.read(path, DataFrame)
            reference_tables[filename] = df
            report_check(
                "Step 0 raw schema $(filename)",
                names(df) == EXPECTED_REFERENCE_COLUMNS[filename] && nrow(df) > 0,
                "$(nrow(df)) rows",
            )
        catch err
            report_exception("Step 0 raw schema $(filename)", err)
        end
    end

    try
        construction_manifest = JSON.parsefile(joinpath(
            SYNTHETIC_DATA_ROOT,
            REFERENCE_INPUT_PREFIX,
            "manifest.json",
        ))
        file_names = Set(String.(collect(values(construction_manifest["files"]))))
        manifest_ok =
            get(construction_manifest, "synthetic_only", false) === true &&
            get(construction_manifest, "reference_implementation", false) === true &&
            Int(construction_manifest["year"]) == VERIFY_YEAR &&
            string(construction_manifest["output_filename"]) == "20260827.jld2" &&
            string(construction_manifest["source_method"]["doi"]) ==
                "10.1038/s41467-025-66083-2" &&
            Float64(construction_manifest["algorithm_parameters"][
                "binary_support_prior_multiplier"
            ]) > 0.0 &&
            file_names == Set(keys(EXPECTED_REFERENCE_COLUMNS))
        report_check("Step 0 synthetic-only manifest guard", manifest_ok)

        false_marker_refused = mktempdir() do guard_root
            guard_manifest_path = reference_manifest_path(guard_root, VERIFY_YEAR)
            mkpath(dirname(guard_manifest_path))
            guard_manifest = deepcopy(construction_manifest)
            guard_manifest["synthetic_only"] = false
            open(guard_manifest_path, "w") do io
                JSON.print(io, guard_manifest, 2)
                write(io, '\n')
            end
            try
                load_reference_manifest(guard_root, VERIFY_YEAR)
                false
            catch err
                occursin(
                    "not explicitly marked synthetic_only=true",
                    sprint(showerror, err),
                )
            end
        end
        report_check(
            "Step 0 refuses a non-synthetic manifest before reading inputs",
            false_marker_refused,
        )

        nodes_source = reference_tables["node_accounts.csv"]
        node_ids_ok = all(
            id -> occursin(r"^SYN\d{4}-E$", string(id)) ||
                startswith(string(id), "Others-"),
            nodes_source.FACTSET_ENTITY_ID,
        )
        b2b_ids_ok = all(
            id -> occursin(r"^SYN\d{4}-E$", string(id)),
            vcat(
                reference_tables["b2b_revenue_percent.csv"].SUPPLIER_ENTITY_ID,
                reference_tables["b2b_revenue_percent.csv"].CUSTOMER_ENTITY_ID,
                reference_tables["b2b_binary.csv"].SUPPLIER_ENTITY_ID,
                reference_tables["b2b_binary.csv"].CUSTOMER_ENTITY_ID,
            ),
        )
        bol_ids_ok = all(
            id -> occursin(r"^SYN\d{4}-E$", string(id)),
            vcat([
                vcat(table.EXPORTER_ENTITY_ID, table.IMPORTER_ENTITY_ID)
                for table in (
                    reference_tables["bol_weight_hs_usd.csv"],
                    reference_tables["bol_weight_only.csv"],
                    reference_tables["bol_binary.csv"],
                )
            ]...),
        )
        report_check(
            "Step 0 raw records contain only overtly synthetic identities",
            node_ids_ok && b2b_ids_ok && bol_ids_ok,
        )
        report_check(
            "all five documented link categories are non-empty",
            all(
                nrow(reference_tables[name]) > 0
                for name in (
                    "b2b_revenue_percent.csv",
                    "b2b_binary.csv",
                    "bol_weight_hs_usd.csv",
                    "bol_weight_only.csv",
                    "bol_binary.csv",
                )
            ),
        )
        revenue_pairs = Set(
            (
                string(row.SUPPLIER_ENTITY_ID),
                string(row.CUSTOMER_ENTITY_ID),
            )
            for row in eachrow(reference_tables["b2b_revenue_percent.csv"])
        )
        b2b_binary_pairs = Set(
            (
                string(row.SUPPLIER_ENTITY_ID),
                string(row.CUSTOMER_ENTITY_ID),
            )
            for row in eachrow(reference_tables["b2b_binary.csv"])
        )
        bol_numeric_pairs = Set(
            (
                string(row.EXPORTER_ENTITY_ID),
                string(row.IMPORTER_ENTITY_ID),
            )
            for table in (
                reference_tables["bol_weight_hs_usd.csv"],
                reference_tables["bol_weight_only.csv"],
            )
            for row in eachrow(table)
        )
        bol_binary_pairs = Set(
            (
                string(row.EXPORTER_ENTITY_ID),
                string(row.IMPORTER_ENTITY_ID),
            )
            for row in eachrow(reference_tables["bol_binary.csv"])
        )
        report_check(
            "fixture exercises numeric-over-binary source precedence",
            !isempty(intersect(revenue_pairs, b2b_binary_pairs)) &&
            !isempty(intersect(bol_numeric_pairs, bol_binary_pairs)),
        )
    catch err
        report_exception("Step 0 raw-record and manifest guards", err)
    end

    try
        countries_json = JSON.parsefile(joinpath(
            SYNTHETIC_BASE_PATH,
            "data/GHG_related/gistfile1.txt",
        ))
        required_json_keys = Set([
            "alpha2Code", "alpha3Code", "borders", "capital", "currencies",
            "flag", "languages", "name", "population", "region", "subregion",
            "timezones",
        ])
        json_ok = length(countries_json) == length(VERIFY_COUNTRIES) &&
                  all(Set(keys(row)) == required_json_keys for row in countries_json)
        report_check("country JSON object schema", json_ok)
    catch err
        report_exception("country JSON object schema", err)
    end

    try
        facility_naics = DataFrame(XLSX.readtable(
            joinpath(SYNTHETIC_BASE_PATH, "data/GHG/US/f_NAISC.xlsx"),
            string(VERIFY_YEAR),
        ))
        report_check(
            "EPA workbook sheet and columns",
            names(facility_naics) == ["GHGRP_ID", "NAICS_CODE"] && nrow(facility_naics) > 0,
            "$(nrow(facility_naics)) rows",
        )
    catch err
        report_exception("EPA workbook sheet and columns", err)
    end

    try
        sic_path = joinpath(SYNTHETIC_BASE_PATH, "data/tmp_files/df_SIC_desc.jld2")
        @load sic_path df_SIC_desc
        report_check(
            "SIC-description JLD2 schema",
            names(df_SIC_desc) == ["SIC_CODE", "SIC_DESC"] && nrow(df_SIC_desc) > 0,
        )
    catch err
        report_exception("SIC-description JLD2 schema", err)
    end

    nt_EMRIO = nothing
    try
        emrio_path = joinpath(
            SYNTHETIC_DATA_ROOT,
            "IO/EIO/EMRIO/2015/20260827.jld2",
        )
        @load emrio_path nt_EMRIO reference_build_audit
        required_fields = Set([
            :EMRIO_T, :T_q_RoWd, :T_RoW_qd, :T_RoW_RoWd,
            :EMRIO_xq, :EMRIO_xqd, :xRoW, :xRoWd,
            :EMRIO_wqd, :EMRIO_yq, :EMRIO_yq_matrix, :wRoWd, :yRoW,
            :y_RoW_q, :att_q, :att_qd, :att_r, :att_rs, :att_s,
        ])
        report_check(
            "EMRIO NamedTuple interface",
            required_fields ⊆ Set(propertynames(nt_EMRIO)),
        )

        n = size(nt_EMRIO.EMRIO_T, 1)
        dimensions_ok =
            size(nt_EMRIO.EMRIO_T) == (n, n) &&
            size(nt_EMRIO.T_q_RoWd) == (n, 1) &&
            size(nt_EMRIO.T_RoW_qd) == (1, n) &&
            length(nt_EMRIO.EMRIO_xq) == n &&
            length(nt_EMRIO.EMRIO_xqd) == n &&
            nrow(nt_EMRIO.att_q) == n &&
            nrow(nt_EMRIO.att_qd) == n
        report_check("EMRIO block dimensions", dimensions_ok, "tracked matrix $(n)×$(n)")

        required_att_columns = Set([
            "FACTSET_ENTITY_ID", "SECTOR_CODE", "LABEL", "DATE", "CURRENCY",
            "ISO_COUNTRY", "FACTSET_ENTITY_ID_SEGMENT", "PROPER_NAME",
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
            "ROW_SECTOR_CODE", "FACTSET_ENTITY_ID_SEGMENT_SUB_COMMODITY",
            "FF_COMMODITY_SALES_modified_estimated_unconsolidated_cpq",
        ])
        attributes_ok =
            required_att_columns ⊆ Set(names(nt_EMRIO.att_q)) &&
            required_att_columns ⊆ Set(names(nt_EMRIO.att_qd)) &&
            "ROW_NUM" in names(nt_EMRIO.att_q) &&
            "COL_NUM" in names(nt_EMRIO.att_qd)
        report_check("EMRIO attribute-table columns", attributes_ok)

        full_T = [
            nt_EMRIO.EMRIO_T nt_EMRIO.T_q_RoWd
            nt_EMRIO.T_RoW_qd nt_EMRIO.T_RoW_RoWd
        ]
        x_row = vcat(collect(nt_EMRIO.EMRIO_xq), Float64(nt_EMRIO.xRoW))
        x_col = vcat(vec(Array(nt_EMRIO.EMRIO_xqd)), Float64(nt_EMRIO.xRoWd))
        row_residual = x_row .- vec(sum(full_T, dims=2))
        col_residual = x_col .- vec(sum(full_T, dims=1))
        A = sparse(full_T) .* transpose(1.0 ./ x_col)
        max_coefficient_sum = maximum(vec(sum(A, dims=1)))
        report_check(
            "EMRIO row and column balances are positive",
            minimum(row_residual) > 0.0 && minimum(col_residual) > 0.0,
            "min final demand=$(minimum(row_residual)); min value added=$(minimum(col_residual))",
        )
        report_check(
            "EMRIO Leontief safety bound",
            minimum(nonzeros(sparse(full_T))) >= 0.0 && max_coefficient_sum < 0.6,
            "maximum column sum=$(round(max_coefficient_sum, digits=6))",
        )

        entity_ids = String.(nt_EMRIO.att_qd.FACTSET_ENTITY_ID)
        proper_names = String.(nt_EMRIO.att_qd.PROPER_NAME)
        ids_ok = all(
            id -> startswith(id, "SYN") || startswith(id, "Others-"),
            entity_ids,
        )
        names_ok = all(
            name -> startswith(name, "Synthetic Company ") || name == "other companies",
            proper_names,
        )
        report_check("EMRIO contains only overtly synthetic identities", ids_ok && names_ok)

        category_audit = reference_build_audit.category_audit
        expected_categories = Set([
            "b2b_revenue_percent",
            "b2b_binary",
            "bol_weight_hs_usd",
            "bol_weight_only",
            "bol_binary",
        ])
        category_files = Dict(
            "b2b_revenue_percent" => "b2b_revenue_percent.csv",
            "b2b_binary" => "b2b_binary.csv",
            "bol_weight_hs_usd" => "bol_weight_hs_usd.csv",
            "bol_weight_only" => "bol_weight_only.csv",
            "bol_binary" => "bol_binary.csv",
        )
        audit_interface_ok =
            reference_build_audit.synthetic_only === true &&
            reference_build_audit.reference_implementation === true &&
            reference_build_audit.source_schema_version == 1 &&
            reference_build_audit.source_method_doi ==
                "10.1038/s41467-025-66083-2" &&
            names(category_audit) == [
                "CATEGORY", "RECORD_COUNT", "EXPANDED_PAIR_COUNT",
                "ALLOCATED_VALUE_USD", "ALLOCATION_MODE",
            ] &&
            Set(String.(category_audit.CATEGORY)) == expected_categories &&
            all(category_audit.RECORD_COUNT .> 0) &&
            all(category_audit.EXPANDED_PAIR_COUNT .> 0) &&
            all(category_audit.ALLOCATED_VALUE_USD .> 0.0) &&
            all(
                Int(row.RECORD_COUNT) == nrow(reference_tables[category_files[string(row.CATEGORY)]])
                for row in eachrow(category_audit)
            )
        report_check(
            "Step 0 JLD2 embeds complete five-category provenance",
            audit_interface_ok,
        )

        node_source = reference_tables["node_accounts.csv"]
        company_sales = Dict{String,Float64}()
        for row in eachrow(node_source)
            string(row.NODE_TYPE) == "NOS" || continue
            entity = string(row.FACTSET_ENTITY_ID)
            company_sales[entity] = get(company_sales, entity, 0.0) +
                Float64(row.FF_SALES_modified_estimated_unconsolidated_cpq)
        end
        revenue_source = reference_tables["b2b_revenue_percent.csv"]
        expected_revenue_value = sum(
            company_sales[string(row.SUPPLIER_ENTITY_ID)] *
            Float64(row.REVENUE_PERCENT) / 100.0
            for row in eachrow(revenue_source)
        )
        bol_value_source = reference_tables["bol_weight_hs_usd.csv"]
        expected_bol_value = sum(Float64.(bol_value_source.TRANSACTION_VALUE_USD))
        hs_source = reference_tables["hs_unit_values.csv"]
        unit_value = Dict(
            string(row.HS_CODE) => Float64(row.UNIT_VALUE_USD_PER_KG)
            for row in eachrow(hs_source)
        )
        bol_weight_source = reference_tables["bol_weight_only.csv"]
        expected_weight_value = sum(
            Float64(row.WEIGHT_KG) * unit_value[string(row.HS_CODE)]
            for row in eachrow(bol_weight_source)
        )
        audited_values = Dict(
            string(row.CATEGORY) => Float64(row.ALLOCATED_VALUE_USD)
            for row in eachrow(category_audit)
        )
        numeric_links_preserved =
            isapprox(
                audited_values["b2b_revenue_percent"],
                expected_revenue_value;
                rtol=1e-10,
                atol=1e-8,
            ) &&
            isapprox(
                audited_values["bol_weight_hs_usd"],
                expected_bol_value;
                rtol=1e-10,
                atol=1e-8,
            ) &&
            isapprox(
                audited_values["bol_weight_only"],
                expected_weight_value;
                rtol=1e-10,
                atol=1e-8,
            )
        report_check(
            "Step 0 preserves all three numeric-link valuation rules",
            numeric_links_preserved,
        )

        observed_sector_blocks = Dict{NTuple{4,String},Float64}()
        matrix_i, matrix_j, matrix_v = findnz(sparse(nt_EMRIO.EMRIO_T))
        for index in eachindex(matrix_v)
            supplier = matrix_i[index]
            customer = matrix_j[index]
            key = (
                string(nt_EMRIO.att_q[supplier, :ISO_COUNTRY]),
                string(nt_EMRIO.att_q[supplier, :SECTOR_CODE]),
                string(nt_EMRIO.att_qd[customer, :ISO_COUNTRY]),
                string(nt_EMRIO.att_qd[customer, :SECTOR_CODE]),
            )
            observed_sector_blocks[key] = get(observed_sector_blocks, key, 0.0) +
                Float64(matrix_v[index])
        end
        sector_source = reference_tables["sector_transactions.csv"]
        sector_errors = Float64[]
        for row in eachrow(sector_source)
            key = (
                string(row.SUPPLIER_COUNTRY),
                string(row.SUPPLIER_SECTOR_CODE),
                string(row.CUSTOMER_COUNTRY),
                string(row.CUSTOMER_SECTOR_CODE),
            )
            push!(
                sector_errors,
                get(observed_sector_blocks, key, 0.0) -
                    Float64(row.TRANSACTION_VALUE_USD),
            )
        end
        maximum_sector_error = maximum_absolute(sector_errors)
        audit_balance_ok =
            maximum_sector_error <= 1e-7 &&
            reference_build_audit.maximum_sector_block_residual <= 1e-7 &&
            reference_build_audit.maximum_row_margin_residual <= 1e-7 &&
            reference_build_audit.maximum_column_margin_residual <= 1e-7 &&
            reference_build_audit.maximum_ras_iterations <= 10_000 &&
            isapprox(
                reference_build_audit.matrix_transaction_total,
                sum(Float64.(sector_source.TRANSACTION_VALUE_USD));
                rtol=1e-12,
                atol=1e-7,
            )
        report_check(
            "Step 0 preserves every sector MRIO block and RAS margin",
            audit_balance_ok,
            "maximum sector-block error=$(maximum_sector_error)",
        )
    catch err
        report_exception("EMRIO structural and balance checks", err)
    end

    for country in VERIFY_COUNTRIES
        try
            path = joinpath(
                SYNTHETIC_DATA_ROOT,
                "IO/EIO/DEIO", country, string(VERIFY_YEAR),
                "data_20260827.jld2",
            )
            @load path nt_data_country_r
            required = Set([
                :IOT_SUT, :C_i_j, :C_i_sic, :C_j_sic, :C_i_sic_col,
                :C_j_sic_col, :num_i, :num_j, :desc_i, :desc_j,
            ])
            fields_ok = required ⊆ Set(propertynames(nt_data_country_r))
            n_sector = nrow(nt_data_country_r.num_j)
            dimensions_ok =
                size(nt_data_country_r.IOT_SUT.x_j) == (1, n_sector) &&
                size(nt_data_country_r.C_i_j) == (n_sector, n_sector) &&
                size(nt_data_country_r.C_i_sic) == (n_sector, n_sector) &&
                size(nt_data_country_r.C_j_sic) == (n_sector, n_sector) &&
                names(nt_data_country_r.num_j) == ["COL_NUMBER", "SECTOR_CODE"] &&
                names(nt_data_country_r.C_j_sic_col) == ["SIC_CODE", "COL_NUMBER"]
            report_check(
                "country IO interface $(country)",
                fields_ok && dimensions_ok,
                "$(n_sector) sectors",
            )
        catch err
            report_exception("country IO interface $(country)", err)
        end
    end

    try
        segment_path = joinpath(
            SYNTHETIC_DATA_ROOT,
            "tmp/nt_arranged_base_segment_20260827.jld2",
        )
        @load segment_path nt_arranged_base_segment
        segment_table =
            nt_arranged_base_segment.segment.ff_segbus_af_watt_sales_va_conv_segment
        industry_full = nt_arranged_base_segment.industry_mapping.full
        segment_required = Set([
            "FSYM_ID", "DATE", "FF_SEGMENT_TYPE", "FF_SEGMENT_NUM", "CURRENCY",
            "LABEL", "SALES", "FF_SIC_CODE", "FACTSET_ENTITY_ID",
            "ISO_COUNTRY", "FACTSET_ENTITY_ID_SEGMENT", "PROPER_NAME",
        ])
        industry_required = Set([
            "PROPER_NAME", "FACTSET_ENTITY_ID", "FACTSET_ENTITY_ID_SEGMENT",
            "LABEL", "FF_SIC_CODE", "SALES", "ISO_COUNTRY", "DATE",
        ])
        report_check(
            "segment-base nested interface",
            segment_required ⊆ Set(names(segment_table)) &&
            industry_required ⊆ Set(names(industry_full)) &&
            nrow(segment_table) > 0 && nrow(industry_full) > 0,
            "$(nrow(segment_table)) segments",
        )
    catch err
        report_exception("segment-base nested interface", err)
    end

    return manifest, nt_EMRIO
end

function expected_output_files()
    files = String[]
    for country in VERIFY_COUNTRIES
        push!(files, joinpath("i_x_g", string(VERIFY_YEAR), country * ".csv"))
        push!(files, joinpath("g_S1_$(VERIFY_YEAR)", country * ".csv"))
    end
    append!(files, [
        joinpath(string(VERIFY_YEAR), "emrio_agg_$(VERIFY_TAG).jld2"),
        joinpath(string(VERIFY_YEAR), "q_est_$(VERIFY_TAG).csv"),
        joinpath("figures", "df_p_SIC_S123.csv"),
        joinpath("figures", "df_fig1_$(VERIFY_TAG).csv"),
        joinpath("figures", "df_c_$(VERIFY_TAG).csv"),
        joinpath("figures", "g_CDP_$(VERIFY_YEAR).csv"),
        joinpath("figures", "df_fig1_country_appendix_$(VERIFY_TAG).csv"),
    ])
    return files
end

function verify_outputs_exist_and_are_finite()
    section("V1–V3 — Pipeline outputs and Scope decomposition")

    outputs = expected_output_files()
    report_check(
        "all Step 1–5 outputs exist and are non-empty",
        all_files_nonempty(SYNTHETIC_OUTPUT_PATH, outputs),
        "$(length(outputs)) required files",
    )
    checkpoint_files = [
        "11_step4_loaded_objects.csv",
        "12_step4_matrix_construction.csv",
        "13_step4_leontief_inverse_trace.csv",
        "14_step4_scope23_equation_checks.csv",
    ]
    report_check(
        "isolated Step 4 checkpoints exist and are non-empty",
        all_files_nonempty(SYNTHETIC_CHECKPOINT_PATH, checkpoint_files),
        SYNTHETIC_CHECKPOINT_PATH,
    )

    csv_outputs = filter(path -> endswith(path, ".csv"), outputs)
    finite_ok = true
    for rel in csv_outputs
        try
            df = CSV.read(joinpath(SYNTHETIC_OUTPUT_PATH, rel), DataFrame)
            finite_ok &= nrow(df) > 0 && numeric_values_are_finite(df)
        catch err
            finite_ok = false
            report_exception("parse output $(rel)", err)
        end
    end
    report_check("all numeric output values are finite", finite_ok)

    q_path = joinpath(
        SYNTHETIC_OUTPUT_PATH,
        string(VERIFY_YEAR),
        "q_est_$(VERIFY_TAG).csv",
    )
    q_est = CSV.read(q_path, DataFrame)
    required_q = [
        "ISO_COUNTRY", "SECTOR_CODE", "FACTSET_ENTITY_ID",
        "FACTSET_ENTITY_ID_SEGMENT_SUB", "g_S1", "g_S2_EMRIO",
        "g_S23_EMRIO", "g_S3_T",
    ]
    report_check("q_est output schema", names(q_est) == required_q && nrow(q_est) > 0)

    nonnegative_ok = all(
        value >= -1e-8
        for column in [:g_S1, :g_S2_EMRIO, :g_S23_EMRIO, :g_S3_T]
        for value in Float64.(q_est[!, column])
    )
    report_check("Scope 1/2/2+3/3 outputs are non-negative", nonnegative_ok)

    decomposition_error = maximum(abs.(
        Float64.(q_est.g_S2_EMRIO) .+
        Float64.(q_est.g_S3_T) .-
        Float64.(q_est.g_S23_EMRIO)
    ))
    report_check(
        "Scope 2 + Scope 3 = Scope 2+3 for every row",
        decomposition_error <= 1e-6,
        "maximum absolute error=$(decomposition_error)",
    )

    q_ids_ok = all(
        id -> startswith(string(id), "SYN") || startswith(string(id), "Others-"),
        q_est.FACTSET_ENTITY_ID,
    )
    report_check("final output contains only synthetic entity IDs", q_ids_ok)
    return q_est
end

function verify_leontief_multiplier()
    section("V4 — Leontief construction")

    agg_path = joinpath(
        SYNTHETIC_OUTPUT_PATH,
        string(VERIFY_YEAR),
        "emrio_agg_$(VERIFY_TAG).jld2",
    )
    try
        @load agg_path agg emrio_att_r emrio_country_list emrio_info_qd
        A = agg.A
        IA = Matrix(agg.I_EMRIO - A)
        L = inv(IA)
        residual = IA * L - Matrix{Float64}(I, size(IA, 1), size(IA, 2))
        inverse_error = maximum(abs.(residual))
        f_direct = vec(Array(agg.f))
        multiplier = vec(agg.f * L)
        multiplier_gap = minimum(multiplier .- f_direct)
        max_column_sum = maximum(vec(sum(A, dims=1)))

        report_check(
            "aggregated coefficient matrix is productive",
            minimum(nonzeros(sparse(A))) >= -1e-12 && max_column_sum < 1.0,
            "maximum column sum=$(round(max_column_sum, digits=6))",
        )
        report_check(
            "Leontief inverse residual",
            inverse_error <= 1e-8,
            "max |(I-A)L-I|=$(inverse_error)",
        )
        report_check(
            "total multiplier is at least direct intensity",
            multiplier_gap >= -1e-8,
            "minimum e-f=$(multiplier_gap)",
        )
        report_check(
            "aggregated country list is the synthetic country set",
            Set(String.(emrio_country_list)) == Set(VERIFY_COUNTRIES),
        )
        return agg, emrio_info_qd
    catch err
        report_exception("Leontief construction", err)
        return nothing, nothing
    end
end

function verify_scope1_mass_balance(emrio_info_qd)
    section("V5 — Scope 1 country-sector mass balance")
    emrio_info_qd === nothing && return

    id_to_sector = Dict{Tuple{String,String},String}()
    for row in eachrow(emrio_info_qd)
        ismissing(row.SECTOR_CODE) && continue
        key = (string(row.FACTSET_ENTITY_ID_SEGMENT_SUB), string(row.ISO_COUNTRY))
        value = string(row.SECTOR_CODE)
        if haskey(id_to_sector, key) && id_to_sector[key] != value
            report_check("unambiguous subsegment-to-sector mapping", false, string(key))
            return
        end
        id_to_sector[key] = value
    end

    observed = Dict{Tuple{String,String},Float64}()
    all_rows_mapped = true
    for country in VERIFY_COUNTRIES
        path = joinpath(
            SYNTHETIC_OUTPUT_PATH,
            "g_S1_$(VERIFY_YEAR)",
            country * ".csv",
        )
        df = CSV.read(path, DataFrame)
        for row in eachrow(df)
            key = (string(row.FACTSET_ENTITY_ID_SEGMENT_SUB), country)
            if !haskey(id_to_sector, key)
                all_rows_mapped = false
                continue
            end
            sector_key = (country, id_to_sector[key])
            observed[sector_key] = get(observed, sector_key, 0.0) + Float64(row.g_S1)
        end
    end
    report_check("every Step 2 row maps to an EMRIO sector", all_rows_mapped)

    expected = Dict{Tuple{String,String},Float64}()
    for country in VERIFY_COUNTRIES
        df = CSV.read(joinpath(
            SYNTHETIC_OUTPUT_PATH,
            "i_x_g",
            string(VERIFY_YEAR),
            country * ".csv",
        ), DataFrame)
        for row in eachrow(df)
            expected[(country, string(row.SECTOR_CODE))] = Float64(row.GHG6)
        end
    end

    keys_match = Set(keys(observed)) == Set(keys(expected))
    errors = Float64[]
    if keys_match
        for key in keys(expected)
            push!(errors, observed[key] - expected[key])
        end
    end
    max_error = keys_match ? maximum_absolute(errors) : Inf
    totals_ok = keys_match && all(
        isapprox(observed[key], expected[key]; atol=1e-4, rtol=1e-8)
        for key in keys(expected)
    )
    report_check(
        "company plus OS Scope 1 equals sector emissions",
        totals_ok,
        "maximum absolute country-sector error=$(max_error)",
    )
end

function verify_branch_coverage(manifest, emrio_info_qd, q_est, agg)
    section("V6 — Disclosure branches and precedence")
    emrio_info_qd === nothing && return

    id_to_entity = Dict{Tuple{String,String},String}()
    for row in eachrow(emrio_info_qd)
        key = (string(row.FACTSET_ENTITY_ID_SEGMENT_SUB), string(row.ISO_COUNTRY))
        id_to_entity[key] = string(row.FACTSET_ENTITY_ID)
    end

    source_entities = Dict(
        "CDP" => Set{String}(),
        "USEPA" => Set{String}(),
        "METI" => Set{String}(),
    )
    source_countries = Dict(
        "CDP" => Set{String}(),
        "USEPA" => Set{String}(),
        "METI" => Set{String}(),
    )
    os_rows = 0
    for country in VERIFY_COUNTRIES
        df = CSV.read(joinpath(
            SYNTHETIC_OUTPUT_PATH,
            "g_S1_$(VERIFY_YEAR)",
            country * ".csv",
        ), DataFrame)
        for row in eachrow(df)
            sub_id = string(row.FACTSET_ENTITY_ID_SEGMENT_SUB)
            source = ismissing(row.SOURCE_S1) ? "" : strip(string(row.SOURCE_S1))
            if startswith(sub_id, "Others-")
                os_rows += 1
            elseif haskey(source_entities, source)
                entity = id_to_entity[(sub_id, country)]
                push!(source_entities[source], entity)
                push!(source_countries[source], country)
            end
        end
    end

    disclosure_manifest = manifest["disclosures"]
    report_check(
        "CDP branch matched expected entities",
        length(source_entities["CDP"]) == Int(disclosure_manifest["cdp_entity_count"]),
        "$(length(source_entities["CDP"])) entities",
    )
    report_check(
        "USA EPA branch matched expected non-CDP entities",
        length(source_entities["USEPA"]) ==
        Int(disclosure_manifest["epa_non_cdp_entity_count"]) &&
        source_countries["USEPA"] == Set(["USA"]),
        "$(length(source_entities["USEPA"])) entities",
    )
    report_check(
        "Japan MOE branch matched expected non-CDP entities",
        length(source_entities["METI"]) ==
        Int(disclosure_manifest["meti_non_cdp_entity_count"]) &&
        source_countries["METI"] == Set(["JPN"]),
        "$(length(source_entities["METI"])) entities",
    )
    report_check(
        "one OS residual row exists per country-sector",
        os_rows == length(VERIFY_COUNTRIES) * Int(manifest["sector_count_per_country"]),
        "$(os_rows) rows",
    )
    report_check(
        "Scope 2 energy path is non-degenerate",
        sum(Float64.(q_est.g_S2_EMRIO)) > 0.0,
        "Scope 2 total=$(sum(Float64.(q_est.g_S2_EMRIO)))",
    )
    if agg !== nothing
        report_check(
            "unmatched named nodes were aggregated to OS",
            size(agg.T_agg, 1) < Int(manifest["emrio_tracked_node_count"]) + 1,
            "$(Int(manifest["emrio_tracked_node_count"]) + 1) → $(size(agg.T_agg, 1)) nodes",
        )
    end

    cdp = CSV.read(joinpath(
        SYNTHETIC_BASE_PATH,
        "data/GHG/GHG_CDP/g_CDP.csv",
    ), DataFrame)
    cdp_ids = Set(String.(cdp.FACTSET_ENTITY_ID))
    report_check(
        "CDP takes precedence over EPA",
        isempty(intersect(cdp_ids, source_entities["USEPA"])),
    )
    report_check(
        "CDP takes precedence over Japan MOE",
        isempty(intersect(cdp_ids, source_entities["METI"])),
    )

    try
        epa = CSV.read(joinpath(
            SYNTHETIC_BASE_PATH,
            "data/GHG/US/g_EPA_f_2015.csv",
        ), DataFrame)
        naics = DataFrame(XLSX.readtable(
            joinpath(SYNTHETIC_BASE_PATH, "data/GHG/US/f_NAISC.xlsx"),
            string(VERIFY_YEAR),
        ))
        epa = innerjoin(epa, naics, on=:GHGRP_ID)
        non_cdp_mask = [!(string(id) in cdp_ids) for id in epa.FACTSET_ENTITY_ID]
        epa = epa[non_cdp_mask, :]

        bea = CSV.read(joinpath(
            SYNTHETIC_BASE_PATH,
            "data/tmp_files/bea_naics_2012_2017_concordance.csv",
        ), DataFrame)
        naics_to_sector = Dict(
            normalized_integer_code(row.NAICS_2012) => string(row.BEA)
            for row in eachrow(bea)
        )

        classes = Set{String}()
        for group in groupby(epa, :FACTSET_ENTITY_ID)
            entity = string(first(group.FACTSET_ENTITY_ID))
            facility_sectors = Set(
                naics_to_sector[normalized_integer_code(code)]
                for code in group.NAICS_CODE
            )
            eio_sectors = Set(String.(
                emrio_info_qd[
                    emrio_info_qd.FACTSET_ENTITY_ID .== entity,
                    :SECTOR_CODE,
                ],
            ))
            if issubset(eio_sectors, facility_sectors)
                push!(classes, "I")
            elseif issubset(facility_sectors, eio_sectors)
                push!(classes, "II")
            else
                push!(classes, "III")
            end
        end
        report_check(
            "EPA Cases I, II, and III are all exercised",
            classes == Set(["I", "II", "III"]),
            join(sort(collect(classes)), ","),
        )
        report_check(
            "EPA input intentionally overlaps CDP",
            !isempty(intersect(cdp_ids, Set(String.(
                CSV.read(joinpath(
                    SYNTHETIC_BASE_PATH,
                    "data/GHG/US/g_EPA_f_2015.csv",
                ), DataFrame).FACTSET_ENTITY_ID
            )))),
        )
    catch err
        report_exception("EPA case and precedence ground truth", err)
    end

    try
        meti = CSV.read(joinpath(
            SYNTHETIC_BASE_PATH,
            "data/GHG/JPN_METI_2015_gS1.csv",
        ), DataFrame)
        meti_entities = Set{String}()
        for sub_id in meti.FACTSET_ENTITY_ID_SEGMENT_SUB
            push!(meti_entities, id_to_entity[(string(sub_id), "JPN")])
        end
        report_check(
            "Japan MOE input intentionally overlaps CDP",
            !isempty(intersect(cdp_ids, meti_entities)),
        )
    catch err
        report_exception("Japan MOE precedence ground truth", err)
    end
end

function verify_figure_data_and_rendering()
    section("V7 — Figure-ready data and rendering")
    fig_dir = joinpath(SYNTHETIC_OUTPUT_PATH, "figures")
    figure_csvs = [
        "df_p_SIC_S123.csv",
        "df_fig1_$(VERIFY_TAG).csv",
        "df_c_$(VERIFY_TAG).csv",
        "g_CDP_$(VERIFY_YEAR).csv",
        "df_fig1_country_appendix_$(VERIFY_TAG).csv",
    ]
    parsed_ok = true
    for name in figure_csvs
        try
            df = CSV.read(joinpath(fig_dir, name), DataFrame)
            parsed_ok &= nrow(df) > 0 && numeric_values_are_finite(df)
        catch err
            parsed_ok = false
            report_exception("parse figure data $(name)", err)
        end
    end
    report_check("all five figure CSVs parse and are non-empty", parsed_ok)

    triangle = CSV.read(joinpath(fig_dir, "df_p_SIC_S123.csv"), DataFrame)
    triangle_totals =
        Float64.(triangle.g_S1) .+
        Float64.(triangle.g_S2) .+
        Float64.(triangle.g_S3)
    country = CSV.read(joinpath(fig_dir, "df_fig1_$(VERIFY_TAG).csv"), DataFrame)
    plottable_values =
        all(triangle_totals .> 0.0) &&
        all(Float64.(country.g_S3_est) .> 0.0) &&
        all(Float64.(country.g_S3_CDP_c) .> 0.0)
    report_check("figure values satisfy plot-domain requirements", plottable_values)

    if get(ENV, "SCOPE3_SKIP_PLOT_RENDER", "0") == "1"
        report_check(
            "Python figure rendering",
            true,
            "explicitly skipped by SCOPE3_SKIP_PLOT_RENDER=1",
        )
        return
    end

    python = get(ENV, "SCOPE3_PYTHON", "")
    if isempty(python)
        detected = Sys.which("python")
        detected === nothing && (detected = Sys.which("python3"))
        python = detected === nothing ? "" : detected
    end
    if isempty(python) || !isfile(python)
        report_check("Python figure rendering", false, "python3 not found")
        return
    end

    plots_dir = joinpath(@__DIR__, "..", "plots")
    render_specs = [
        (
            "country",
            [
                joinpath(plots_dir, "fig_country.py"),
                "--input", joinpath(fig_dir, "df_fig1_$(VERIFY_TAG).csv"),
                "--output", joinpath(fig_dir, "synthetic_verification_country.pdf"),
            ],
            joinpath(fig_dir, "synthetic_verification_country.pdf"),
        ),
        (
            "triangle",
            [
                joinpath(plots_dir, "fig_triangle.py"),
                "--input", joinpath(fig_dir, "df_p_SIC_S123.csv"),
                "--output", joinpath(fig_dir, "synthetic_verification_triangle.pdf"),
            ],
            joinpath(fig_dir, "synthetic_verification_triangle.pdf"),
        ),
        (
            "boxplot",
            [
                joinpath(plots_dir, "fig_boxplot.py"),
                "--input", joinpath(fig_dir, "df_c_$(VERIFY_TAG).csv"),
                "--cdp", joinpath(fig_dir, "g_CDP_$(VERIFY_YEAR).csv"),
                "--output", joinpath(fig_dir, "synthetic_verification_boxplot.pdf"),
            ],
            joinpath(fig_dir, "synthetic_verification_boxplot.pdf"),
        ),
    ]

    rendering_ok = true
    for (label, arguments, output) in render_specs
        try
            command = Cmd(vcat([python], arguments))
            withenv("MPLBACKEND" => "Agg") do
                run(command)
            end
            rendering_ok &= isfile(output) && filesize(output) > 1000
        catch err
            rendering_ok = false
            report_exception("render $(label) figure", err)
        end
    end
    report_check("three core Python figures render to non-empty PDFs", rendering_ok)
end

function main()
    println("=" ^ 76)
    println("Synthetic replication verifier")
    println("This validates workflow executability and invariants, not paper values.")
    println("=" ^ 76)
    println("Synthetic root: ", SYNTHETIC_ROOT)
    println("Output path:    ", SYNTHETIC_OUTPUT_PATH)

    manifest = nothing
    nt_EMRIO = nothing
    try
        manifest, nt_EMRIO = verify_input_inventory_and_schemas()
    catch err
        report_exception("input verification harness", err)
    end

    q_est = nothing
    try
        q_est = verify_outputs_exist_and_are_finite()
    catch err
        report_exception("output verification harness", err)
    end

    agg = nothing
    emrio_info_qd = nothing
    try
        agg, emrio_info_qd = verify_leontief_multiplier()
    catch err
        report_exception("Leontief verification harness", err)
    end

    try
        verify_scope1_mass_balance(emrio_info_qd)
    catch err
        report_exception("Scope 1 mass-balance harness", err)
    end

    if manifest !== nothing && q_est !== nothing
        try
            verify_branch_coverage(manifest, emrio_info_qd, q_est, agg)
        catch err
            report_exception("branch-coverage harness", err)
        end
    end

    try
        verify_figure_data_and_rendering()
    catch err
        report_exception("figure verification harness", err)
    end

    println()
    println("=" ^ 76)
    if isempty(FAILURES)
        println("PASS: all $(PASSED[]) synthetic workflow checks passed.")
        println("The workflow is executable; synthetic outputs do not reproduce paper values.")
        println("=" ^ 76)
        return
    end

    println("FAIL: $(length(FAILURES)) check(s) failed after $(PASSED[]) passed checks:")
    for failure in FAILURES
        println("  - ", failure)
    end
    println("=" ^ 76)
    exit(1)
end

main()
