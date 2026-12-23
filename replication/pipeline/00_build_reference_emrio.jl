# ============================================================================
# 00_build_reference_emrio.jl — Build a synthetic EMRIO from raw link records.
#
# This step is activated only by an explicit synthetic-only manifest under
# <DATA_ROOT>/IO/EIO/EMRIO/{YEAR}/reference_inputs/. Licensed/production runs
# continue to load their prebuilt EMRIO and never enter this code path.
# ============================================================================

include(joinpath(@__DIR__, "..", "config.jl"))
include(joinpath(@__DIR__, "..", "lib", "reference_emrio_builder.jl"))

println("=" ^ 60)
println("  Step 0: Synthetic EMRIO Reference Construction")
println("=" ^ 60)
println("Reading synthetic node accounts, sector transactions, and five link classes...")

reference_emrio_path, reference_build_audit = build_reference_emrio(
    IMPORT_PATH,
    YEAR,
)

println("Built tracked matrix: ", reference_build_audit.node_count, " nodes")
println(
    "Balanced sector blocks: ",
    reference_build_audit.sector_block_count,
    " (max residual ",
    reference_build_audit.maximum_sector_block_residual,
    ")",
)
for row in eachrow(reference_build_audit.category_audit)
    println(
        "  ",
        row.CATEGORY,
        ": ",
        row.RECORD_COUNT,
        " records, allocated ",
        round(row.ALLOCATED_VALUE_USD, digits=6),
        " USD",
    )
end
println("Step 0 complete. EMRIO: ", reference_emrio_path)
