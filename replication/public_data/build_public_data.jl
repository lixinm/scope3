#!/usr/bin/env julia

"""
Build the redistributable source-data subset and its machine-readable manifest.

The source tree is resolved in this order:
  1. SCOPE3_SOURCE_BASE_PATH
  2. SCOPE3_BASE_PATH
  3. the sibling directory named `supplychain`

The resolved directory must contain `data/`. Restricted inputs are read only to
produce the explicitly documented public-safe derivatives below; they are never
copied wholesale.
"""

using CSV
using DataFrames
using JLD2
using SHA
using Dates

const PUBLIC_DIR = normpath(@__DIR__)
const SOURCES_DIR = joinpath(PUBLIC_DIR, "sources")

function source_base_path()
    candidates = String[]
    haskey(ENV, "SCOPE3_SOURCE_BASE_PATH") && push!(candidates, ENV["SCOPE3_SOURCE_BASE_PATH"])
    haskey(ENV, "SCOPE3_BASE_PATH") && push!(candidates, ENV["SCOPE3_BASE_PATH"])
    push!(candidates, normpath(joinpath(PUBLIC_DIR, "..", "..", "..", "supplychain")))

    for candidate in candidates
        base = abspath(candidate)
        isdir(joinpath(base, "data")) && return base
    end
    error("No source tree containing data/ was found. Set SCOPE3_SOURCE_BASE_PATH.")
end

function require_file(path::AbstractString)
    isfile(path) || error("Required input is missing: $(path)")
    return path
end

function copy_curated(source_base::AbstractString, relative_input::AbstractString,
                      relative_output::AbstractString)
    src = require_file(joinpath(source_base, "data", relative_input))
    dst = joinpath(PUBLIC_DIR, relative_output)
    mkpath(dirname(dst))
    cp(src, dst; force=true)
    return src
end

function input_mtime_utc(path::AbstractString)
    dt = Dates.unix2datetime(stat(path).mtime)
    return Dates.format(dt, dateformat"yyyy-mm-ddTHH:MM:SS") * "Z"
end

function sha256_hex(path::AbstractString)
    return bytes2hex(sha256(read(path)))
end

function build()
    source_base = source_base_path()
    mkpath(SOURCES_DIR)

    copied = Dict{String,String}()

    # EDGAR non-CO2 is the CC BY 4.0 component. The IEA-EDGAR CO2 component
    # is deliberately excluded because its licence prohibits derivatives.
    copied["sources/edgar/df_non_CO2.csv"] = copy_curated(
        source_base, "GHG/Edgar/df_non_CO2.csv", "sources/edgar/df_non_CO2.csv")
    copied["sources/edgar/df_ipcc_sic.csv"] = copy_curated(
        source_base, "GHG/Edgar/df_ipcc_sic.csv", "sources/edgar/df_ipcc_sic.csv")

    copied["sources/epa/f_NAISC.xlsx"] = copy_curated(
        source_base, "GHG/US/f_NAISC.xlsx", "sources/epa/f_NAISC.xlsx")

    # Remove every company/name/matching field from the retained EPA-to-FactSet
    # working table. The released rows contain only EPA facility identifiers,
    # gas types and reported emissions.
    epa_input = require_file(joinpath(source_base, "data", "GHG", "US", "g_EPA_f_2015.csv"))
    epa = CSV.read(epa_input, DataFrame)
    required_epa = [:GHGRP_ID, :GHG_type, :g_f]
    all(name -> name in propertynames(epa), required_epa) ||
        error("EPA input does not contain the expected public columns")
    epa_public = unique(select(epa, required_epa))
    sort!(epa_public, [:GHGRP_ID, :GHG_type])
    epa_output_rel = "sources/epa/g_EPA_f_2015_public.csv"
    epa_output = joinpath(PUBLIC_DIR, epa_output_rel)
    CSV.write(epa_output, epa_public)
    copied[epa_output_rel] = epa_input

    copied["sources/reference/bea_naics_2012_2017_concordance.csv"] = copy_curated(
        source_base,
        "tmp_files/bea_naics_2012_2017_concordance.csv",
        "sources/reference/bea_naics_2012_2017_concordance.csv")

    sic_input = require_file(joinpath(source_base, "data", "tmp_files", "df_SIC_desc.jld2"))
    sic_store = JLD2.load(sic_input)
    haskey(sic_store, "df_SIC_desc") || error("SIC input is missing df_SIC_desc")
    sic = sic_store["df_SIC_desc"]
    required_sic = [:SIC_CODE, :SIC_DESC]
    all(name -> name in propertynames(sic), required_sic) ||
        error("SIC input does not contain the expected columns")
    sic_public = unique(select(sic, required_sic))
    sort!(sic_public, :SIC_CODE)
    sic_output_rel = "sources/reference/df_SIC_desc.csv"
    sic_output = joinpath(PUBLIC_DIR, sic_output_rel)
    CSV.write(sic_output, sic_public)
    copied[sic_output_rel] = sic_input

    copied["sources/reference/gistfile1.txt"] = copy_curated(
        source_base, "GHG_related/gistfile1.txt", "sources/reference/gistfile1.txt")

    metadata = Dict(
        "sources/edgar/df_non_CO2.csv" => (
            source_input="data/GHG/Edgar/df_non_CO2.csv",
            source="EDGAR v7.0 (2022) non-CO2 greenhouse-gas component",
            source_url="https://edgar.jrc.ec.europa.eu/index.php/dataset_ghg70",
            version="v7.0 (2022); retained 2015 country-sector extract",
            license="CC BY 4.0",
            license_url="https://creativecommons.org/licenses/by/4.0/",
            transformation="Copied from the retained processed input without value changes",
            consumer="lib/load_emissions_data.jl::load_edgar_data"),
        "sources/edgar/df_ipcc_sic.csv" => (
            source_input="data/GHG/Edgar/df_ipcc_sic.csv",
            source="Project-authored EDGAR IPCC-sector to 1987 SIC concordance",
            source_url="https://edgar.jrc.ec.europa.eu/index.php/dataset_ghg70",
            version="retained project mapping",
            license="Project-authored arrangement: CC BY 4.0; source taxonomies retain their terms",
            license_url="https://creativecommons.org/licenses/by/4.0/",
            transformation="Copied without value changes",
            consumer="lib/load_emissions_data.jl::load_edgar_data"),
        "sources/epa/f_NAISC.xlsx" => (
            source_input="data/GHG/US/f_NAISC.xlsx",
            source="US EPA Greenhouse Gas Reporting Program facility NAICS data",
            source_url="https://www.epa.gov/ghgreporting/data-sets",
            version="reporting years 2010-2017; retained workbook",
            license="US government work; public domain",
            license_url="https://edg.epa.gov/EPA_Data_License.html",
            transformation="Copied without value changes; eight annual worksheets",
            consumer="lib/scope1_epa.jl"),
        "sources/epa/g_EPA_f_2015_public.csv" => (
            source_input="data/GHG/US/g_EPA_f_2015.csv",
            source="US EPA GHGRP 2015 facility greenhouse-gas data",
            source_url="https://www.epa.gov/ghgreporting/data-sets",
            version="2015; retained project extract",
            license="US government work; public domain",
            license_url="https://edg.epa.gov/EPA_Data_License.html",
            transformation="Selected GHGRP_ID, GHG_type and g_f; removed names, FactSet IDs and matching provenance; de-duplicated and sorted",
            consumer="public inspection; licensed full run uses lib/scope1_epa.jl"),
        "sources/reference/bea_naics_2012_2017_concordance.csv" => (
            source_input="data/tmp_files/bea_naics_2012_2017_concordance.csv",
            source="US BEA industry and US Census NAICS concordance tables",
            source_url="https://www.census.gov/naics/concordances/concordances.html",
            version="2012-to-2017 NAICS; retained project join",
            license="US government works; public domain",
            license_url="https://www.usa.gov/government-copyright",
            transformation="Copied project-assembled concordance without value changes",
            consumer="lib/scope1_epa.jl"),
        "sources/reference/df_SIC_desc.csv" => (
            source_input="data/tmp_files/df_SIC_desc.jld2",
            source="1987 Standard Industrial Classification descriptions",
            source_url="https://www.osha.gov/data/sic-manual",
            version="1987 SIC; retained project table",
            license="US government work; public domain",
            license_url="https://www.usa.gov/government-copyright",
            transformation="Extracted df_SIC_desc from JLD2; selected SIC_CODE and SIC_DESC; de-duplicated and sorted",
            consumer="lib/figure_data.jl"),
        "sources/reference/gistfile1.txt" => (
            source_input="data/GHG_related/gistfile1.txt",
            source="REST Countries v2-style country metadata snapshot",
            source_url="https://github.com/apilayer/restcountries",
            version="snapshot retained by authors; upstream commit and acquisition date not recorded",
            license="MPL 2.0",
            license_url="https://www.mozilla.org/MPL/2.0/",
            transformation="Copied without value changes",
            consumer="lib/load_emissions_data.jl::load_iea_data"),
    )

    rows = NamedTuple[]
    for relative_path in sort(collect(keys(metadata)))
        output_path = joinpath(PUBLIC_DIR, relative_path)
        isfile(output_path) || error("Build did not create $(relative_path)")
        m = metadata[relative_path]
        source_path = copied[relative_path]
        push!(rows, (
            file=relative_path,
            sha256=sha256_hex(output_path),
            handling_pattern=relative_path == "sources/epa/g_EPA_f_2015_public.csv" ? "P2" : "P1",
            bytes=filesize(output_path),
            source_input=m.source_input,
            source=m.source,
            source_url=m.source_url,
            version=m.version,
            download_date="not recorded",
            retained_input_mtime_utc=input_mtime_utc(source_path),
            license=m.license,
            license_url=m.license_url,
            transformation=m.transformation,
            pipeline_consumer=m.consumer,
        ))
    end
    CSV.write(joinpath(PUBLIC_DIR, "MANIFEST.csv"), DataFrame(rows))

    println("Built $(length(rows)) public source files and MANIFEST.csv")
    println("Source acquisition dates were not present in the retained metadata; see PROVENANCE.md.")
end

build()
