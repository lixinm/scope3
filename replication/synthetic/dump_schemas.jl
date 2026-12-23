#!/usr/bin/env julia

# Record dimensions, field names and Julia types without saving cell values.
# Schema exports can contain restricted metadata. Keep them local.

using CSV
using DataFrames
using JLD2
using JSON
using SparseArrays
using XLSX

const SYNTHETIC_DIR = @__DIR__
const DEFAULT_INTERNAL_DIR = joinpath(SYNTHETIC_DIR, ".internal")

function require_directory(env_name::String)
    value = get(ENV, env_name, "")
    isempty(value) && error("Set $env_name before running this audit mode.")
    isdir(value) || error("$env_name does not exist or is not a directory: $value")
    return abspath(value)
end

function dataframe_schema(df::AbstractDataFrame)
    columns = Vector{Dict{String,Any}}()
    for name in names(df)
        column = df[!, name]
        push!(columns, Dict(
            "name" => String(name),
            "eltype" => string(eltype(column)),
            "allows_missing" => Missing <: eltype(column),
        ))
    end
    return Dict(
        "kind" => "DataFrame",
        "rows" => nrow(df),
        "columns_count" => ncol(df),
        "columns" => columns,
    )
end

function value_schema(value; depth::Int=0, max_depth::Int=8)
    depth > max_depth && return Dict(
        "kind" => "depth_limit",
        "type" => string(typeof(value)),
    )

    if value isa AbstractDataFrame
        return dataframe_schema(value)
    elseif value isa NamedTuple
        fields = Dict{String,Any}()
        for field in propertynames(value)
            fields[String(field)] = value_schema(
                getproperty(value, field);
                depth=depth + 1,
                max_depth=max_depth,
            )
        end
        return Dict(
            "kind" => "NamedTuple",
            "type" => string(typeof(value)),
            "fields" => fields,
        )
    elseif value isa AbstractDict
        return Dict(
            "kind" => "Dict",
            "type" => string(typeof(value)),
            "length" => length(value),
            "key_type" => string(keytype(value)),
            "value_type" => string(valtype(value)),
        )
    elseif value isa SparseMatrixCSC
        return Dict(
            "kind" => "SparseMatrixCSC",
            "type" => string(typeof(value)),
            "eltype" => string(eltype(value)),
            "dimensions" => collect(size(value)),
        )
    elseif value isa AbstractArray
        return Dict(
            "kind" => "Array",
            "type" => string(typeof(value)),
            "eltype" => string(eltype(value)),
            "dimensions" => collect(size(value)),
        )
    else
        return Dict(
            "kind" => "ScalarOrStruct",
            "type" => string(typeof(value)),
        )
    end
end

function read_csv_as_pipeline(path::String, relative_path::String)
    if relative_path == "GHG/IEA/concordance_IEA_SIC.csv"
        return CSV.read(path, DataFrame, types=Dict(:SIC_CODE => String))
    elseif relative_path == "GHG/Edgar/df_ipcc_sic.csv"
        return CSV.read(path, DataFrame, types=Dict("SIC_CODE" => String))
    elseif relative_path == "GHG/JPN_METI_2015_g_i.csv"
        return CSV.read(path, DataFrame, types=Dict(:SECTOR_CODE => String))
    else
        return CSV.read(path, DataFrame)
    end
end

function tabular_schema(base_path::String)
    csv_files = [
        "GHG/GHG_CDP/g_CDP.csv",
        "GHG/GHG_CDP/subr_gS1_CDP.csv",
        "GHG/GHG_CDP/subr_gS2_CDP.csv",
        "GHG/GHG_CDP/g_CDP_S3.csv",
        "GHG/GHG_CDP/g_CDP_S3_upstream.csv",
        "GHG/IEA/IEA_all.csv",
        "GHG/IEA/concordance_IEA_SIC.csv",
        "GHG/IEA/energy_emission_factor.csv",
        "GHG/Edgar/df_ipcc_sic.csv",
        "GHG/Edgar/df_non_CO2.csv",
        "GHG/Edgar/df_EDGAR_CO2.csv",
        "GHG/US/g_EPA_f_2015.csv",
        "GHG/JPN_METI_2015_g_i.csv",
        "GHG/JPN_METI_2015_gS1.csv",
        "tmp_files/bea_naics_2012_2017_concordance.csv",
        "for_app/p_SIC_mod.csv",
    ]

    result = Dict{String,Any}()
    for relative_path in csv_files
        path = joinpath(base_path, "data", relative_path)
        isfile(path) || error("Missing real input: $path")
        println("Auditing schema: data/$relative_path")
        result["data/$relative_path"] = dataframe_schema(
            read_csv_as_pipeline(path, relative_path),
        )
    end

    xlsx_relative = "GHG/US/f_NAISC.xlsx"
    xlsx_path = joinpath(base_path, "data", xlsx_relative)
    isfile(xlsx_path) || error("Missing real input: $xlsx_path")
    println("Auditing schema: data/$xlsx_relative [sheet 2015]")
    result["data/$xlsx_relative"] = dataframe_schema(
        DataFrame(XLSX.readtable(xlsx_path, "2015")),
    )

    json_relative = "GHG_related/gistfile1.txt"
    json_path = joinpath(base_path, "data", json_relative)
    isfile(json_path) || error("Missing real input: $json_path")
    json_rows = JSON.parsefile(json_path)
    json_keys = isempty(json_rows) ? String[] : sort!(String.(collect(keys(first(json_rows)))))
    result["data/$json_relative"] = Dict(
        "kind" => "JSON array of objects",
        "rows" => length(json_rows),
        "object_keys" => json_keys,
    )

    sic_path = joinpath(base_path, "data", "tmp_files", "df_SIC_desc.jld2")
    isfile(sic_path) || error("Missing real input: $sic_path")
    println("Auditing schema: data/tmp_files/df_SIC_desc.jld2")
    result["data/tmp_files/df_SIC_desc.jld2"] = value_schema(
        JLD2.load(sic_path, "df_SIC_desc"),
    )

    return result
end

function factset_schema(data_root::String)
    result = Dict{String,Any}()
    files = [
        "FactSet/Financial/ff_sec_entity.txt",
        "FactSet/Shipping/sc_ship_sec_entity.txt",
        "FactSet/Supplychain/ent_scr_sec_entity.txt",
    ]
    for relative_path in files
        path = joinpath(data_root, relative_path)
        isfile(path) || error("Missing real input: $path")
        println("Auditing schema: <DATA_ROOT>/$relative_path")
        result["<DATA_ROOT>/$relative_path"] = dataframe_schema(
            CSV.read(path, DataFrame, delim='|'),
        )
    end
    return result
end

function country_io_schema(data_root::String, countries::AbstractVector{<:AbstractString})
    result = Dict{String,Any}()
    for country in countries
        path = joinpath(
            data_root,
            "IO", "EIO", "DEIO", country, "2015", "data_20240224.jld2",
        )
        isfile(path) || error("Missing real input: $path")
        println("Loading country IO schema for $country (large JLD2; values are not written)...")
        value = JLD2.load(path, "nt_data_country_r")
        result["<DATA_ROOT>/IO/EIO/DEIO/$country/2015/data_*.jld2"] = value_schema(value)
        value = nothing
        GC.gc()
    end
    return result
end

function emrio_schema(data_root::String)
    path = joinpath(data_root, "IO", "EIO", "EMRIO", "2015", "20240228.jld2")
    isfile(path) || error("Missing real input: $path")
    println("Loading EMRIO schema (very large JLD2; values are not written)...")
    return Dict(
        "<DATA_ROOT>/IO/EIO/EMRIO/2015/*.jld2" => value_schema(
            JLD2.load(path, "nt_EMRIO"),
        ),
    )
end

function segment_base_schema(data_root::String)
    path = joinpath(data_root, "tmp", "nt_arranged_base_segment_20231210.jld2")
    isfile(path) || error("Missing real input: $path")
    println("Loading arranged segment-base schema (large JLD2; values are not written)...")
    return Dict(
        "<DATA_ROOT>/tmp/nt_arranged_base_segment_*.jld2" => value_schema(
            JLD2.load(path, "nt_arranged_base_segment"),
        ),
    )
end

function write_schema(payload::Dict{String,Any}, mode::String)
    output_dir = abspath(get(ENV, "SCOPE3_SCHEMA_OUTPUT_DIR", DEFAULT_INTERNAL_DIR))
    mkpath(output_dir)
    output_path = joinpath(output_dir, "schemas_$mode.json")
    open(output_path, "w") do io
        JSON.print(io, payload, 2)
        write(io, '\n')
    end
    println("Schema report written to $output_path")
end

function main()
    mode = get(ENV, "SCOPE3_SCHEMA_MODE", "tabular")
    payload = Dict{String,Any}(
        "mode" => mode,
        "contains_values" => false,
        "warning" => "Local schema report. Metadata may be subject to provider restrictions.",
    )

    if mode == "tabular"
        payload["files"] = tabular_schema(require_directory("SCOPE3_REAL_BASE_PATH"))
    elseif mode == "factset"
        payload["files"] = factset_schema(require_directory("SCOPE3_REAL_DATA_ROOT"))
    elseif mode == "country_io"
        countries = split(get(ENV, "SCOPE3_SCHEMA_COUNTRIES", "USA,JPN,DEU"), ',')
        payload["files"] = country_io_schema(
            require_directory("SCOPE3_REAL_DATA_ROOT"),
            countries,
        )
    elseif mode == "emrio"
        payload["files"] = emrio_schema(require_directory("SCOPE3_REAL_DATA_ROOT"))
    elseif mode == "segment_base"
        payload["files"] = segment_base_schema(require_directory("SCOPE3_REAL_DATA_ROOT"))
    else
        error("Unknown SCOPE3_SCHEMA_MODE=$mode")
    end

    write_schema(payload, mode)
end

main()
