# ============================================================================
# config.jl — Central configuration for the replication package.
# Paths are configurable through the SCOPE3 environment variables.
# See DATA_DEPENDENCIES.md and DATA_ROOT_DEPENDENCIES.md for input paths.
# ============================================================================

# ---- Paths ----
# Directory containing the emissions and reference data under data/.
const BASE_PATH = get(ENV, "SCOPE3_BASE_PATH", "./")

# Directory containing the EMRIO, DEIO and FactSet inputs.
const IMPORT_PATH = get(ENV, "SCOPE3_DATA_ROOT", "./data/")

# ---- Parameters ----
const YEAR = 2015
const GHG_TYPE = "GHG6"

# Use the same file tag for all steps.
const OUTPUT_TAG = "20240406"

# EMRIO version selection.
#   "auto" = automatically pick the JLD2 file with the highest version number
#   or specify a fixed version string, e.g. "7"
const EMRIO_VERSION = "auto"

# ---- Countries ----
# Set to `nothing` to use the full country list from the EMRIO database.
# Or provide a vector of ISO country codes to process only a subset,
# e.g. ["USA", "JPN", "GBR"] for faster testing.
const COUNTRY_LIST_OVERRIDE = nothing

# ---- Output control ----
# Whether to write intermediate JLD2 files (Step 3 aggregation results).
# Set to `false` to save disk space if you only need final outputs.
const WRITE_INTERMEDIATE = true

# ---- Derived paths (do not edit) ----
const DATA_PATH = joinpath(BASE_PATH, "data")
const REPLICATION_DIR = @__DIR__                          # this file's directory
# Use separate output directories for licensed and synthetic runs.
const OUTPUT_PATH = get(
    ENV,
    "SCOPE3_OUTPUT_PATH",
    joinpath(REPLICATION_DIR, "output"),
)
const PUBLIC_CHECKPOINT_PATH = get(
    ENV,
    "SCOPE3_CHECKPOINT_PATH",
    joinpath(REPLICATION_DIR, "public_data", "checkpoints"),
)
const ORIG_OUTPUT_PATH = joinpath(BASE_PATH, "output")    # original output (read-only, for verification)
const EMRIO_PATH = joinpath(IMPORT_PATH, "IO/EIO/EMRIO", string(YEAR))
