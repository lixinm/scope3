#!/usr/bin/env julia

"""Audit public source files and aggregate checkpoints for restricted-data leakage."""

using CSV
using DataFrames
using SHA
using XLSX
using Dates

const PUBLIC_DIR = normpath(@__DIR__)
const CHECKPOINT_DIR = joinpath(PUBLIC_DIR, "checkpoints")
const AUDIT_LOG = joinpath(PUBLIC_DIR, "AUDIT_LOG.md")
const FORBIDDEN_HEADERS = Set([
    "FACTSET_ENTITY_ID", "FACTSET_ENTITY_ID_SEGMENT",
    "FACTSET_ENTITY_ID_SEGMENT_SUB", "PROPER_NAME", "ENTITY_PROPER_NAME",
    "ISIN", "ACCOUNT_NAME", "FACILITY_NAME", "MATCHING_SOURCE",
])
const IEA_SCHEMA = Set(["COUNTRY", "PRODUCT", "YEAR", "FLOW", "UNIT", "VALUE"])
const CDP_MARKERS = Set(["ISIN", "ACCOUNT_NAME", "G_S1", "G_S2", "G_S3_CDP_C"])
const FACTSET_ID = r"^[0-9A-Z]{6}-[0-9A-Z]$"
const ISIN = r"^[A-Z]{2}[A-Z0-9]{9}[0-9]$"
const EXCLUDED_BASENAMES = Set([
    "g_CDP.csv", "subr_gS1_CDP.csv", "subr_gS2_CDP.csv", "g_CDP_S3.csv",
    "g_CDP_S3_upstream.csv", "IEA_all.csv", "concordance_IEA_SIC.csv",
    "energy_emission_factor.csv", "df_EDGAR_CO2.csv", "JPN_METI_2015_g_i.csv",
    "JPN_METI_2015_gS1.csv", "g_EPA_f_2015.csv", "p_SIC_mod.csv",
])
const RESTRICTED_RELATIVE_PATHS = [
    "GHG/GHG_CDP/g_CDP.csv",
    "GHG/GHG_CDP/subr_gS1_CDP.csv",
    "GHG/GHG_CDP/subr_gS2_CDP.csv",
    "GHG/GHG_CDP/g_CDP_S3.csv",
    "GHG/GHG_CDP/g_CDP_S3_upstream.csv",
    "GHG/IEA/IEA_all.csv",
    "GHG/IEA/concordance_IEA_SIC.csv",
    "GHG/IEA/energy_emission_factor.csv",
    "GHG/Edgar/df_EDGAR_CO2.csv",
    "GHG/JPN_METI_2015_g_i.csv",
    "GHG/JPN_METI_2015_gS1.csv",
    "GHG/US/g_EPA_f_2015.csv",
    "for_app/p_SIC_mod.csv",
]

mutable struct Findings
    files::Int
    tables::Int
    cells::Int
    forbidden_headers::Vector{String}
    factset_ids::Vector{String}
    isins::Vector{String}
    iea_schemas::Vector{String}
    cdp_schemas::Vector{String}
    excluded_names::Vector{String}
end

Findings() = Findings(0, 0, 0, String[], String[], String[], String[], String[], String[])
sha256_hex(path::AbstractString) = bytes2hex(sha256(read(path)))

function inspect_headers!(findings::Findings, label::String, headers)
    normalized = Set(uppercase.(strip.(string.(headers))))
    forbidden = sort([header for header in normalized
                      if header in FORBIDDEN_HEADERS || startswith(header, "FACTSET_ENTITY_ID")])
    isempty(forbidden) || push!(findings.forbidden_headers,
                                "$(label): $(join(forbidden, ", "))")
    issubset(IEA_SCHEMA, normalized) && push!(findings.iea_schemas, label)
    length(intersect(normalized, CDP_MARKERS)) >= 2 && push!(findings.cdp_schemas, label)
end

function inspect_values!(findings::Findings, label::String, values)
    for value in values
        ismissing(value) && continue
        s = uppercase(strip(string(value)))
        findings.cells += 1
        occursin(FACTSET_ID, s) && length(findings.factset_ids) < 20 &&
            push!(findings.factset_ids, "$(label): $(s)")
        occursin(ISIN, s) && length(findings.isins) < 20 &&
            push!(findings.isins, "$(label): $(s)")
    end
end

function inspect_csv!(findings::Findings, path::String, label::String)
    table = CSV.read(path, DataFrame)
    findings.tables += 1
    inspect_headers!(findings, label, names(table))
    inspect_values!(findings, label, Matrix(table))
end

function inspect_xlsx!(findings::Findings, path::String, label::String)
    XLSX.openxlsx(path) do workbook
        for sheet_name in XLSX.sheetnames(workbook)
            table = DataFrame(XLSX.gettable(workbook[sheet_name]))
            sheet_label = "$(label)#$(sheet_name)"
            findings.tables += 1
            inspect_headers!(findings, sheet_label, names(table))
            inspect_values!(findings, sheet_label, Matrix(table))
        end
    end
end

function inspect_text!(findings::Findings, path::String, label::String)
    findings.tables += 1
    text = read(path, String)
    # Token scanning catches IDs without treating legitimate country names as companies.
    inspect_values!(findings, label, split(text, r"[^A-Za-z0-9-]+"))
end

function data_files()
    files = String[]
    for directory in [joinpath(PUBLIC_DIR, "sources"), CHECKPOINT_DIR]
        isdir(directory) || continue
        for (root, _, names_) in walkdir(directory)
            for name in names_
                ext = lowercase(splitext(name)[2])
                ext in [".csv", ".json", ".txt", ".xlsx"] || continue
                push!(files, joinpath(root, name))
            end
        end
    end
    return sort(files)
end

function source_base_path()
    candidates = String[]
    haskey(ENV, "SCOPE3_SOURCE_BASE_PATH") && push!(candidates, ENV["SCOPE3_SOURCE_BASE_PATH"])
    haskey(ENV, "SCOPE3_BASE_PATH") && push!(candidates, ENV["SCOPE3_BASE_PATH"])
    push!(candidates, normpath(joinpath(PUBLIC_DIR, "..", "..", "..", "supplychain")))
    for candidate in candidates
        isdir(joinpath(candidate, "data")) && return abspath(candidate)
    end
    return nothing
end

function run_audit()
    findings = Findings()
    candidates = data_files()
    for path in candidates
        findings.files += 1
        label = replace(relpath(path, PUBLIC_DIR), '\\' => '/')
        basename(path) in EXCLUDED_BASENAMES && push!(findings.excluded_names, label)
        ext = lowercase(splitext(path)[2])
        ext == ".csv" && inspect_csv!(findings, path, label)
        ext == ".xlsx" && inspect_xlsx!(findings, path, label)
        ext in [".json", ".txt"] && inspect_text!(findings, path, label)
    end

    exact_matches = String[]
    restricted_checked = 0
    base = source_base_path()
    if base !== nothing
        restricted_hashes = Dict{String,String}()
        for relative in RESTRICTED_RELATIVE_PATHS
            path = joinpath(base, "data", relative)
            isfile(path) || continue
            restricted_hashes[sha256_hex(path)] = relative
            restricted_checked += 1
        end
        for path in candidates
            digest = sha256_hex(path)
            haskey(restricted_hashes, digest) &&
                push!(exact_matches, "$(relpath(path, PUBLIC_DIR)) == data/$(restricted_hashes[digest])")
        end
    end

    passed = isempty(findings.forbidden_headers) && isempty(findings.factset_ids) &&
             isempty(findings.isins) && isempty(findings.iea_schemas) &&
             isempty(findings.cdp_schemas) && isempty(findings.excluded_names) &&
             isempty(exact_matches)

    open(AUDIT_LOG, "w") do io
        println(io, "# Public-data leakage audit")
        println(io)
        println(io, "- Audit date (UTC): $(Dates.today())")
        println(io, "- Result: **$(passed ? "PASS" : "FAIL")**")
        println(io, "- Data files scanned: $(findings.files)")
        println(io, "- Tables/worksheets scanned: $(findings.tables)")
        println(io, "- Non-missing cells/tokens scanned: $(findings.cells)")
        println(io, "- Restricted source files hash-compared: $(restricted_checked)")
        println(io)
        println(io, "| Test | Findings |")
        println(io, "|---|---:|")
        println(io, "| Forbidden company/name/provenance columns | $(length(findings.forbidden_headers)) |")
        println(io, "| FactSet-format entity identifiers | $(length(findings.factset_ids)) |")
        println(io, "| ISIN-format identifiers | $(length(findings.isins)) |")
        println(io, "| IEA six-key raw schemas | $(length(findings.iea_schemas)) |")
        println(io, "| CDP-like schemas | $(length(findings.cdp_schemas)) |")
        println(io, "| Explicitly excluded filenames | $(length(findings.excluded_names)) |")
        println(io, "| Byte-identical matches to restricted inputs | $(length(exact_matches)) |")
        println(io)
        println(io, "The scan covers every CSV, JSON/TXT data file and XLSX worksheet under")
        println(io, "`sources/` and `checkpoints/`. Identifier checks use the FactSet entity-ID")
        println(io, "shape and the ISO 6166 ISIN shape. The hash comparison is performed only")
        println(io, "when the authors' source tree is available; its count is reported above.")
        if !passed
            println(io, "\n## Findings")
            for (name, values) in [
                ("Forbidden headers", findings.forbidden_headers),
                ("FactSet IDs", findings.factset_ids),
                ("ISINs", findings.isins),
                ("IEA schemas", findings.iea_schemas),
                ("CDP schemas", findings.cdp_schemas),
                ("Excluded names", findings.excluded_names),
                ("Exact restricted matches", exact_matches),
            ]
                isempty(values) && continue
                println(io, "\n### $(name)")
                foreach(value -> println(io, "- `$(value)`"), values)
            end
        end
    end

    println("$(passed ? "PASS" : "FAIL"): wrote $(AUDIT_LOG)")
    passed || exit(1)
end

run_audit()
