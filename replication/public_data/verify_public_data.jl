#!/usr/bin/env julia

using CSV
using DataFrames
using SHA

const PUBLIC_DIR = normpath(@__DIR__)
const MANIFEST_PATH = joinpath(PUBLIC_DIR, "MANIFEST.csv")
const DATA_EXTENSIONS = Set([".csv", ".json", ".txt", ".xlsx"])

sha256_hex(path::AbstractString) = bytes2hex(sha256(read(path)))

function fail(message)
    println(stderr, "FAIL: " * message)
    exit(1)
end

function verify()
    isfile(MANIFEST_PATH) || fail("MANIFEST.csv is missing")
    manifest = CSV.read(MANIFEST_PATH, DataFrame)
    required = [:file, :handling_pattern, :sha256, :bytes, :source_input, :source, :source_url,
                :version, :download_date, :retained_input_mtime_utc, :license,
                :license_url, :transformation, :pipeline_consumer]
    all(name -> name in propertynames(manifest), required) ||
        fail("MANIFEST.csv does not have the required columns")
    nrow(manifest) > 0 || fail("MANIFEST.csv is empty")
    length(unique(manifest.file)) == nrow(manifest) || fail("manifest file paths are not unique")

    listed = Set{String}()
    for row in eachrow(manifest)
        relative = String(row.file)
        (isabspath(relative) || ".." in splitpath(relative)) &&
            fail("unsafe manifest path: $(relative)")
        startswith(relative, "sources/") || fail("manifest entry is outside sources/: $(relative)")
        path = normpath(joinpath(PUBLIC_DIR, relative))
        startswith(path, SOURCES_PREFIX) || fail("manifest path escapes sources/: $(relative)")
        isfile(path) || fail("listed file is missing: $(relative)")
        filesize(path) == Int(row.bytes) || fail("byte count mismatch: $(relative)")
        lowercase(String(row.sha256)) == sha256_hex(path) || fail("SHA-256 mismatch: $(relative)")
        push!(listed, relative)
    end

    present = Set{String}()
    for (root, _, files) in walkdir(joinpath(PUBLIC_DIR, "sources"))
        for file in files
            lowercase(splitext(file)[2]) in DATA_EXTENSIONS || continue
            push!(present, replace(relpath(joinpath(root, file), PUBLIC_DIR), '\\' => '/'))
        end
    end
    listed == present || begin
        missing = sort(collect(setdiff(listed, present)))
        unlisted = sort(collect(setdiff(present, listed)))
        fail("manifest/source inventory mismatch; missing=$(missing), unlisted=$(unlisted)")
    end

    println("PASS: verified $(nrow(manifest)) files against MANIFEST.csv (bytes + SHA-256)")
end

const SOURCES_PREFIX = normpath(joinpath(PUBLIC_DIR, "sources")) * Base.Filesystem.path_separator
verify()
