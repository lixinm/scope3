# Replication Package

**Paper**: "Large Missing Emissions in Corporate Scope 3 Disclosures"

The 2015 analysis estimates Scope 1–3 emissions for **2,026 companies in
36 countries** across 12,226 subsegments. Figure 1 and Table 1 compare
estimates with disclosures from 507 companies reporting Category 1 emissions.
Table 2 covers 5,095 segments.

| Coverage | 2015 |
|---|---|
| EMRIO database described in Methods | 9,466 companies in 121 countries, 20,795 segments and 86,305 subsegments |
| Licensed inputs | 71 country DEIO tables and a 78,676 × 78,676 transaction matrix |
| Step 3 before aggregation | 78,677 × 78,677 after adding the Rest of World account |

## Prerequisites

### Software

- **Julia 1.5.4** (the version used to test this replication package)
- Julia packages locked in `Project.toml` and `Manifest.toml`
- Python 3.9+ packages listed in `requirements.txt`

Install the clean environment from this directory:

```bash
julia --project=. -e 'using Pkg; Pkg.instantiate()'
python -m pip install -r requirements.txt
```

### Data
The licensed workflow uses the following inputs at the paths in `config.jl`.

| Dataset | Description | Used in |
|---------|-------------|---------|
| EMRIO and DEIO | Enterprise and country input-output tables | Steps 1–5 |
| CDP | Carbon Disclosure Project firm-level emissions | Steps 2 and 5 |
| IEA | International Energy Agency CO₂ by sector | Steps 1 and 5 |
| EDGAR | EU emissions database (non-CO₂ gases) | Step 1 |
| EPA | US EPA Greenhouse Gas Reporting Program | Step 2 |
| Japan MOE | Ministry of the Environment greenhouse gas reports | Step 2 |
| FactSet | Company financial data (segments, sales) | Steps 1–5 |

Access to EMRIO and DEIO requires permission from all relevant data providers
under [Katafuchi et al. (2025)](https://doi.org/10.1038/s41467-025-66083-2).
A FactSet licence alone is insufficient. See [access conditions](public_data/ACCESS.md).

### Public bundle and release audit

`public_data/` contains the redistribution-reviewed source/reference subset,
aggregate checkpoints, component licences, file-level provenance, access routes
for excluded inputs, and SHA-256 verification. Verify it with:

```bash
julia --project=. public_data/verify_public_data.jl
julia --project=. public_data/audit_public_data.jl
```

See `public_data/README.md`, `public_data/PROVENANCE.md`, and
`public_data/ACCESS.md` before requesting or preparing licensed inputs.

## Licensed-data run

After setting the data paths described below:

```bash
cd replication/
julia --project=. run_all.jl
```

`run_all.jl` executes analytical Steps 1–5, including all figure-ready CSVs.
When pointed at licensed data, the synthetic Step 0 marker is absent, so the
runner uses the existing EMRIO file without modifying or rebuilding it.
Individual steps can also be run with
`julia --project=. pipeline/<script>.jl`.

## Running the full workflow without proprietary data

The generator creates 19 `BASE_PATH` inputs and 16 source files under
`DATA_ROOT` for a three-country world (USA, Japan, Germany), 60 fictional firms,
and 240 named subsegments. It does not emit a prebuilt EMRIO. Instead, its
`reference_inputs/` directory contains fictional node accounts, sector
transactions, and five raw link classes: B2B revenue percentage, B2B binary,
BoL weight + HS + USD, BoL weight only, and BoL binary. Synthetic Step 0 then
constructs the seventeenth `DATA_ROOT` file, a 265 × 265 `nt_EMRIO` including
RoW. The USA exercises EPA Cases I, II, and III and Japan uses MOE data.
All three countries exercise CDP and Other Sources residuals.

```bash
cd replication/
julia --project=. synthetic/generate_synthetic_data.jl

export SCOPE3_BASE_PATH=/absolute/path/to/replication/synthetic/generated/base_path
export SCOPE3_DATA_ROOT=/absolute/path/to/replication/synthetic/generated/data_root
export SCOPE3_OUTPUT_PATH=/absolute/path/to/replication/synthetic/generated/output
export SCOPE3_CHECKPOINT_PATH=/absolute/path/to/replication/synthetic/generated/checkpoints

julia --project=. run_all.jl
julia --project=. synthetic/verify_synthetic.jl
```

The verifier checks the raw-link schemas and valuation identities, Step 0
provenance and balancing constraints, downstream accounting and numerical
invariants, branch coverage, and plot rendering. Set
`SCOPE3_PYTHON=/path/to/python` if the plotting
dependencies are installed in a non-default interpreter. Plot rendering can
be explicitly skipped with `SCOPE3_SKIP_PLOT_RENDER=1`.

Generated inputs, outputs, checkpoints, and PDFs stay under
`synthetic/generated/` and are git-ignored. The synthetic run validates
that the workflow is executable; it does **not** reproduce or validate the
paper's numerical results. See `synthetic/SCHEMA.md` and
`synthetic/schemas.json` for the human- and machine-readable input contract.

## Configuration

Paths are read from environment variables (see `config.jl`):

```bash
export SCOPE3_BASE_PATH=/path/to/supplychain    # project root
export SCOPE3_DATA_ROOT=/path/to/data           # external data root (<DATA_ROOT>)
```

If unset, the defaults are `./` and `./data/` respectively.

Other parameters live in `config.jl`:

- `YEAR` — analysis year (default: 2015)
- `GHG_TYPE` — greenhouse gas scope (default: "GHG6")
- `COUNTRY_LIST_OVERRIDE` — set to a vector of country codes for testing

For the EXIOBASE comparisons, set these paths from `replication/`.

```bash
export SCOPE3_EXIOBASE_PATH=/path/to/IOT_2015_pxp
export SCOPE3_FIG_PATH="$PWD/output/figures"
export SCOPE3_EXP_OUT="$SCOPE3_FIG_PATH/experiment"
```

The default output directory is `replication/output/`. Set
`SCOPE3_OUTPUT_PATH` and `SCOPE3_CHECKPOINT_PATH` to keep runs separate.
Licensed input data are never modified. In a synthetic run only, Step 0 writes
the derived JLD2 inside the isolated synthetic `DATA_ROOT`.

## Pipeline Structure

### Step 0: Synthetic Reference EMRIO Construction (`pipeline/00_build_reference_emrio.jl`)

- **Method reference**: Katafuchi et al. (2025), Supplementary Methods S3,
  S8, and S9, <https://doi.org/10.1038/s41467-025-66083-2>
- **Input**: synthetic node accounts, sector transactions, and five raw link
  record tables under `IO/EIO/EMRIO/{YEAR}/reference_inputs/`
- **Output**: `IO/EIO/EMRIO/{YEAR}/20260827.jld2`
- Values numeric revenue and BoL records first, allocates residual margins over
  eligible binary links, assigns unsupported residuals to Other Sources, and
  applies constrained RAS within each sector-to-sector block.
- This is a synthetic-scale, documented reference implementation. It does not
  claim byte-for-byte equivalence with the restricted production builder or
  expose a proprietary vendor delivery schema.

### Step 1: Sector-Level Emissions (`pipeline/01_sector_emissions.jl`)
- **SI Reference**: S1 (Eqs. S1-1 to S1-6)
- **Input**: IEA CO₂, EDGAR non-CO₂, country IO tables
- **Output**: `output/i_x_g/{YEAR}/{country}.csv` (71 countries)
- Computes sector-level GHG emissions and output for each country,
  combining IEA CO₂ data with EDGAR non-CO₂ data, and calculates
  the Rest-of-World (RoW) residual.

### Step 2: Scope 1 Subsegment Estimates (`pipeline/02_scope1_subsegments.jl`)
- **SI Reference**: S2 (Eqs. S2-1 to S2-20)
- **Input**: Step 1 output, CDP, EPA, Japan MOE, FactSet segment data
- **Output**: `output/g_S1_{YEAR}/{country}.csv` (71 countries)
- Estimates firm-level Scope 1 emissions by downscaling from
  company → segment → subsegment using the 4-step CDP methodology,
  supplemented by US EPA facility reports and Japan MOE company reports.

### Step 3: EMRIO Aggregation (`pipeline/03_emrio_aggregate.jl`)
- **Paper Reference**: Main Eqs. 3–4 and Supplementary Note 3
- **Input**: Step 2 output, EMRIO database
- **Output**: `output/{YEAR}/emrio_agg_{tag}.jld2`
- Loads the full EMRIO transaction matrix, matches Scope 1 estimates
  to subsegments, builds NOS/OS concordance matrices, and aggregates
  unmatched named segments into their sector's "Other Sources" category.

### Step 4: Leontief & Scope 2/3 (`pipeline/04_scope23.jl`)
- **Paper Reference**: Main Eqs. 5–8 and Supplementary Notes 4 and 5
- **Input**: Step 3 intermediate, country IO tables
- **Output**: `output/{YEAR}/q_est_{tag}.csv` and checkpoints 11–14
- Computes e = f(I − A)⁻¹ and total upstream emissions. Scope 2 uses
  SIC codes 4911, 4922, 4923, 4924 and 4925 (Supplementary Table S2-4).
  Scope 3 is the upstream total less Scope 2.

### Step 5: Figure and table data (`pipeline/05_figure_data.jl`)
- **Input**: Step 4 estimates, EMRIO sales and segment data, and CDP disclosures
- **Output**: Company comparisons, reporting groups and segment records by SIC
  in `output/figures/` for Figures 1–5 and Tables 1–2.

### Step 6: Public checkpoints (`pipeline/06_generate_public_checkpoints.jl`)
- **Input**: Licensed run outputs, EXIOBASE and GLORIA benchmarks, and
  [holdout results](public_data/checkpoints/README.md#checking-the-results)
- **Output**: Checkpoints 01–10 and 15 in `public_data/checkpoints/`.
  Run this step separately from `run_all.jl`.

### Missing Scope 1 Sensitivity Hooks

Sensitivity analyses can reuse the Leontief inverse and energy mappings
while varying sector Scope 1 inputs.

- `generate_scope1_country(...; i_x_g_override=..., clip_negative_os=false,
  return_diagnostics=false)` accepts an in-memory sector-emissions table in
  place of `output/i_x_g/{YEAR}/{country}.csv`, can clip negative "Other
  Sources" residual Scope 1 to zero, and can return diagnostic mass totals.
- `estimate_scope1_epa(...; i_x_g_override=...)` passes the same sector
  override through the USA EPA allocation path, avoiding a disk reload that
  would otherwise ignore the perturbed Scope 1 table.
- `compute_scope23(...; t_Leon_full_override=..., Dict_energy_override=...,
  DICT_energy_Cij_override=...)` and `compute_scope23_cached_L(...)` allow
  repeated Scope 2/3 evaluations to reuse a cached Leontief inverse and
  energy-sector mappings.

## Paper-to-Code Mapping

| Paper | Calculation or input | Code |
|---|---|---|
| Katafuchi et al. (2025), Supp. S3/S8/S9 | Five firm-link classes, allocation, and balance adjustment | `lib/reference_emrio_builder.jl` (synthetic reference Step 0) |
| Main Eq. 1 | Scope 1 subsegment downscaling | `lib/scope1_cdp.jl` |
| Main Eq. 2 | OS residual | `lib/scope1_generate.jl` |
| Main Eq. 3 | EMRIO transaction matrix T | `lib/load_emrio.jl` |
| Main Eq. 4 | Emission intensity vector f | `lib/nos_aggregate.jl` |
| Main Eq. 5 | e = f(I-A)⁻¹ emission multiplier | `lib/scope23_leontief.jl` |
| Main Eq. 6 | Scope 2+3 = e×T | `lib/scope23_leontief.jl` |
| Main Eq. 7 | Scope 2 (energy supply chain) | `lib/scope23_leontief.jl` |
| Main Eq. 8 | Scope 3 = S2+3 - S2 | `lib/scope23_leontief.jl` |
| Figure 1 | Estimated vs. reported Scope 3 by country (`df_fig1_20240406.csv`) | `plots/fig_country_ratio.py` |
| Figure 2 | Intensity by reporting status (`df_c_20240406.csv` and `g_CDP_2015.csv`) | `plots/fig_boxplot.py` |
| Figure 3 | Company intensity by four-digit SIC from Step 5 (`df_p_SIC_S123.csv`) | `plots/fig_sic_intensity.py` |
| Figure 4 | Segment shares (`df_p_SIC_S123.csv`) and 2015 EXIOBASE benchmarks | `plots/fig_triangle_exiobase.py` |
| Figure 5 | Figure 4 data by SIC division and the expanded company comparison (`df_fig1_country_appendix_20240406.csv`) | `plots/fig_triangle_all_exiobase.py` |
| Table 1 | Company counts and shares by country (`df_fig1_20240406.csv`) | `plots/table_country_ratio.py` |
| Table 2 | EMRIO shares by division (checkpoint 08) and overall shares from summed emissions (04) | `pipeline/06_generate_public_checkpoints.jl`, `test/checkpoints.py` |
| SI S1.1 | IEA CO₂ allocation | `lib/arrange_sector.jl` |
| SI S1.2 | EDGAR non-CO₂ | `lib/arrange_sector.jl` |
| SI S1.4 | RoW emissions | `lib/rest_of_world.jl` |
| SI S2.1 | CDP → subsegment | `lib/scope1_cdp.jl` |
| SI S2.2 | Japan MOE → subsegment | `lib/load_emissions_data.jl`, `lib/scope1_generate.jl` |
| SI S2.3 | EPA → subsegment | `lib/scope1_epa.jl` |
| SI S3 | Emission intensity f | `lib/nos_aggregate.jl` |
| Supplementary Table S2-4 | Energy sector SIC codes | `lib/scope23_leontief.jl` |
| Supplementary Notes 4 and 5 | Scope 2 and upstream Scope 3 | `lib/scope23_leontief.jl`, `lib/figure_data.jl` |

## Verification

To compare a run with reference files under `SCOPE3_BASE_PATH/output/`,
run the following commands from `replication/`.

```bash
julia --project=. pipeline/verify_step1.jl   # Compare i_x_g CSVs
julia --project=. pipeline/verify_step2.jl   # Compare g_S1 CSVs
julia --project=. pipeline/verify_step4.jl   # Compare q_est CSV
```

Each verification script reports column-level numerical closeness
(exact match, approximate match within rtol=1e-6, or failure).

## Input files

The licensed workflow uses the [emissions and reference files](DATA_DEPENDENCIES.md)
under `SCOPE3_BASE_PATH/data/` and the [external data files](DATA_ROOT_DEPENDENCIES.md)
under `SCOPE3_DATA_ROOT`. The latter inventory includes the retained version
numbers, all 71 country codes and the file selection rules.

The workflow takes prepared inputs for the FactSet segment database,
Japan's 3EID sector table and matched MOE emissions, and US EPA facilities
matched to companies. The [provenance inventory](public_data/PROVENANCE.md)
explains how each source is handled. See [ACCESS.md](public_data/ACCESS.md)
for provider permissions and reconstruction instructions.

## Runtime requirements

- **Memory**: Allow approximately 40 GB of RAM for the licensed workflow.
- **Julia 1.5 compatibility**: This code uses DataFrames 0.22 syntax.
  Use the package versions in `Manifest.toml`.
- **Reproducibility**: Output file names include a fixed tag (`OUTPUT_TAG`
  in config.jl) to ensure deterministic file names across runs.
