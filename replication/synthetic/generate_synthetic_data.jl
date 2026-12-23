#!/usr/bin/env julia

using CSV
using DataFrames
using JLD2
using JSON
using Random
using SparseArrays
using XLSX

include(joinpath(@__DIR__, "src", "world.jl"))
include(joinpath(@__DIR__, "src", "gen_public_inputs.jl"))
include(joinpath(@__DIR__, "src", "gen_disclosures.jl"))
include(joinpath(@__DIR__, "src", "gen_country_io.jl"))
include(joinpath(@__DIR__, "src", "gen_factset.jl"))
include(joinpath(@__DIR__, "src", "gen_emrio.jl"))

function relative_file_inventory(root::AbstractString)
    files = String[]
    for (directory, _, names) in walkdir(root)
        for name in names
            push!(files, relpath(joinpath(directory, name), root))
        end
    end
    return sort(files)
end

function write_world_manifest(
    world,
    generated_root,
    base_path,
    data_root,
    expected_emrio_path,
)
    cdp_ids = Set(cdp_entity_ids(world))
    epa_ids = world.disclosure_sets["EPA"]
    meti_ids = world.disclosure_sets["METI"]
    data_root_source_files = relative_file_inventory(data_root)
    step0_derived_file = relpath(expected_emrio_path, data_root)

    payload = Dict{String,Any}(
        "synthetic_only" => true,
        "schema_contract_version" => 2,
        "seed" => SYNTHETIC_SEED,
        "year" => SYNTHETIC_YEAR,
        "countries" => world.countries,
        "sector_count_per_country" => nrow(world.sectors),
        "firm_count" => nrow(world.firms),
        "segment_count" => nrow(world.segments),
        "named_subsegment_count" => nrow(world.subsegments),
        "os_node_count" => nrow(world.os_subsegments),
        "emrio_tracked_node_count" => nrow(world.nodes),
        "disclosures" => Dict(
            "cdp_entity_count" => length(cdp_ids),
            "epa_input_entity_count" => length(epa_ids),
            "epa_non_cdp_entity_count" => count(id -> !(id in cdp_ids), epa_ids),
            "meti_input_entity_count" => length(meti_ids),
            "meti_non_cdp_entity_count" => count(id -> !(id in cdp_ids), meti_ids),
        ),
        "required_branch_coverage" => Dict(
            "USA_EPA" => true,
            "JPN_METI" => true,
            "DEU_generic_CDP" => true,
            "EPA_case_I" => true,
            "EPA_case_II" => true,
            "EPA_case_III" => true,
            "CDP_precedence_over_EPA" => true,
            "CDP_precedence_over_METI" => true,
            "unmatched_named_to_OS" => true,
            "energy_scope2" => true,
        ),
        "base_path_files" => relative_file_inventory(base_path),
        "data_root_source_files" => data_root_source_files,
        "step0_derived_files" => [step0_derived_file],
        "data_root_files" => sort(vcat(
            data_root_source_files,
            [step0_derived_file],
        )),
    )

    manifest_path = joinpath(generated_root, "world_manifest.json")
    open(manifest_path, "w") do io
        JSON.print(io, payload, 2)
        write(io, '\n')
    end
    return manifest_path
end

function main()
    generated_root = abspath(get(
        ENV,
        "SCOPE3_SYNTHETIC_OUTPUT_ROOT",
        joinpath(@__DIR__, "generated"),
    ))
    base_path = joinpath(generated_root, "base_path")
    data_root = joinpath(generated_root, "data_root")
    mkpath(base_path)
    mkpath(data_root)

    println("=" ^ 70)
    println("Generating deterministic synthetic replication inputs")
    println("Output root: ", generated_root)
    println("Seed: ", SYNTHETIC_SEED)
    println("=" ^ 70)

    rng = MersenneTwister(SYNTHETIC_SEED)
    world = build_synthetic_world(rng)
    println(
        "World: $(nrow(world.firms)) firms, $(nrow(world.segments)) segments, " *
        "$(nrow(world.subsegments)) named subsegments",
    )

    println("[1/5] Generating IEA, EDGAR, and public reference inputs...")
    generate_public_style_inputs(world, base_path)

    println("[2/5] Generating CDP, EPA, and Japan MOE disclosure inputs...")
    generate_disclosure_inputs(world, base_path)

    println("[3/5] Generating FactSet concordance and segment-base inputs...")
    generate_factset_inputs(world, data_root)

    println("[4/5] Generating country IO inputs...")
    generate_country_io_inputs(world, data_root)

    println("[5/5] Generating raw EMRIO construction records...")
    reference_inputs = generate_emrio_reference_inputs(world, data_root)

    manifest_path = write_world_manifest(
        world,
        generated_root,
        base_path,
        data_root,
        reference_inputs.expected_output_path,
    )

    println()
    println("Synthetic inputs generated successfully.")
    println("Raw EMRIO records: ", reference_inputs.input_dir)
    println("Step 0 will build: ", reference_inputs.expected_output_path)
    println("Manifest: ", manifest_path)
    println()
    println("Run the isolated workflow with:")
    println("  export SCOPE3_BASE_PATH=", base_path)
    println("  export SCOPE3_DATA_ROOT=", data_root)
    println("  export SCOPE3_OUTPUT_PATH=", joinpath(generated_root, "output"))
    println(
        "  export SCOPE3_CHECKPOINT_PATH=",
        joinpath(generated_root, "checkpoints"),
    )
    println("  julia --project=. run_all.jl")
    println("  julia --project=. synthetic/verify_synthetic.jl")
end

main()
