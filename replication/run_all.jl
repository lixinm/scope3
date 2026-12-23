# ============================================================================
# run_all.jl — Master script to run the full replication pipeline.
#
# Usage:
#   cd replication
#   julia --project=. run_all.jl
#
# This script executes all pipeline steps in sequence:
#   Step 0: Synthetic raw links → balanced nt_EMRIO (synthetic fixture only)
#   Step 1: Sector-level emissions (IEA + EDGAR)    → output/i_x_g/{YEAR}/
#   Step 2: Scope 1 subsegment estimates (CDP, EPA, Japan MOE) → output/g_S1_{YEAR}/
#   Step 3: EMRIO aggregation (NOS → OS concordance)  → output/{YEAR}/emrio_agg_*.jld2
#   Step 4: Leontief inverse & Scope 2/3 computation  → output/{YEAR}/q_est_*.csv
#   Step 5: Figure-ready data                              → output/figures/
#
# Each step is self-contained: it loads its own dependencies and reads
# inputs from disk.  Steps communicate only via output files.
#
# Prerequisites:
#   - Julia 1.5.4 with packages: CSV, DataFrames, DataFramesMeta, JLD2,
#     SparseArrays, LinearAlgebra, XLSX
#   - For licensed runs, the inputs in config.jl and the permissions
#     for EMRIO and DEIO described in public_data/ACCESS.md
#
# IMPORTANT: Licensed-data runs write only to OUTPUT_PATH and
#            PUBLIC_CHECKPOINT_PATH. For an explicitly marked synthetic
#            reference package, Step 0 additionally creates the derived EMRIO
#            JLD2 beside its raw construction records under SCOPE3_DATA_ROOT.
# ============================================================================

println("=" ^ 70)
println("Replication Pipeline — Full Run")
println("=" ^ 70)
println()

t_start = time()

# ---- Step 0: Synthetic-only EMRIO reference construction ----
# Production/licensed installations do not contain this marker and therefore
# continue to use their existing EMRIO without any construction-side mutation.
configured_data_root = get(ENV, "SCOPE3_DATA_ROOT", "./data/")
reference_manifest = joinpath(
    configured_data_root,
    "IO", "EIO", "EMRIO", "2015", "reference_inputs", "manifest.json",
)
if isfile(reference_manifest)
    println(">>> Running Step 0: Synthetic EMRIO reference construction...")
    t0 = time()
    include(joinpath(@__DIR__, "pipeline", "00_build_reference_emrio.jl"))
    println("  Step 0 completed in $(round(time() - t0, digits=1))s\n")
else
    println(">>> Step 0 skipped: no synthetic reference manifest detected.\n")
end

# ---- Step 1: Sector-level emissions ----
println(">>> Running Step 1: Sector-level emissions...")
t1 = time()
include(joinpath(@__DIR__, "pipeline", "01_sector_emissions.jl"))
println("  Step 1 completed in $(round(time() - t1, digits=1))s\n")

# ---- Step 2: Scope 1 subsegment estimates ----
println(">>> Running Step 2: Scope 1 subsegment estimates...")
t2 = time()
include(joinpath(@__DIR__, "pipeline", "02_scope1_subsegments.jl"))
println("  Step 2 completed in $(round(time() - t2, digits=1))s\n")

# ---- Step 3: EMRIO aggregation ----
println(">>> Running Step 3: EMRIO aggregation...")
t3 = time()
include(joinpath(@__DIR__, "pipeline", "03_emrio_aggregate.jl"))
println("  Step 3 completed in $(round(time() - t3, digits=1))s\n")

# ---- Step 4: Leontief & Scope 2/3 ----
println(">>> Running Step 4: Leontief & Scope 2/3...")
t4 = time()
include(joinpath(@__DIR__, "pipeline", "04_scope23.jl"))
println("  Step 4 completed in ", round(time() - t4, digits=1), "s\n")

# ---- Step 5: Figure-ready data ----
println(">>> Running Step 5: Figure-ready data...")
t5 = time()
include(joinpath(@__DIR__, "pipeline", "05_figure_data.jl"))
println("  Step 5 completed in ", round(time() - t5, digits=1), "s\n")

# ---- Summary ----
total = round(time() - t_start, digits=1)
println("=" ^ 70)
println("All steps completed in $(total)s")
println()
println("Outputs:")
println("  Sector emissions:  ", joinpath(OUTPUT_PATH, "i_x_g", string(YEAR)))
println("  Scope 1 estimates: ", joinpath(OUTPUT_PATH, "g_S1_$(YEAR)"))
println("  EMRIO aggregation: ", joinpath(OUTPUT_PATH, string(YEAR), "emrio_agg_$(OUTPUT_TAG).jld2"))
println("  Final q_est:       ", joinpath(OUTPUT_PATH, string(YEAR), "q_est_$(OUTPUT_TAG).csv"))
println("  Figure data:       ", joinpath(OUTPUT_PATH, "figures"))
println()
println("To verify against original results, run:")
println("  julia pipeline/verify_step1.jl")
println("  julia pipeline/verify_step2.jl")
println("  julia pipeline/verify_step4.jl")
println("=" ^ 70)
