# scope3

[![Synthetic end-to-end workflow](https://github.com/lixinm/scope3/actions/workflows/synthetic.yml/badge.svg)](https://github.com/lixinm/scope3/actions/workflows/synthetic.yml)

Replication code for the paper **"Large Missing Emissions in Corporate Scope 3 Disclosures."**

The Julia and Python pipeline estimates Scope 1–3 emissions using the
enterprise-level multi-regional input-output (EMRIO) model and company
disclosures. The 2015 analysis covers 2,026 companies in 36 countries.
Figure 1 and Table 1 compare estimates with disclosures from 507 companies
that reported Category 1 emissions.

## Repository layout

```text
replication/
├── config.jl           Central configuration (paths read from ENV vars)
├── run_all.jl          Master pipeline runner
├── lib/                Reusable library functions, including the reference EMRIO builder
├── pipeline/           Synthetic Step 0, Steps 1–5, licensed Step 6, and verification scripts
├── plots/              Figure generation (matplotlib / Julia)
├── notebooks/          Diagnostic and trace notebooks
├── public_data/        Reviewed public sources, provenance and aggregate checkpoints
├── synthetic/          Synthetic raw-record generator, schemas, and invariant verifier
└── output/             All pipeline output (created at runtime)
data/                   Local data root (populated by user; not tracked)
```

See [`replication/README.md`](replication/README.md) for the full pipeline
description, paper-to-code mapping, and verification procedure.

## Pipeline roadmap

```text
      SYNTHETIC MODE                              LICENSED MODE
      ──────────────                              ─────────────
      synthetic/generate_synthetic_data.jl        licensed and public inputs
      fictional world: node accounts, sector      FactSet, CDP, IEA, EDGAR, EPA,
      margins, disclosures, and raw firm-link     Japan MOE, and the authors' EMRIO/DEIO
      records in five link classes                systems
                     │                                        │
                     ▼                                        │
      Step 0  00_build_reference_emrio.jl                     │
              raw link records → balanced nt_EMRIO            │
              (reference implementation;                      │
               skipped outside synthetic mode)                │
                     └────────────────┬───────────────────────┘
                                      ▼
      Step 1  01_sector_emissions.jl     IEA+EDGAR → country-sector Scope 1
                                         accounts            → output/i_x_g/
      Step 2  02_scope1_subsegments.jl   CDP/EPA/Japan MOE + OS residuals →
                                         subsegment Scope 1  → output/g_S1_*/
      Step 3  03_emrio_aggregate.jl      NOS→OS concordance  → output/*/emrio_agg
      Step 4  04_scope23.jl              Leontief inverse, Scope 2 extraction,
                                         g_S3 = g_S23 − g_S2 → output/*/q_est
      Step 5  05_figure_data.jl          figure-ready tables → output/figures/
                                      │
                 ┌────────────────────┼───────────────────────┐
                 ▼                    ▼                       ▼
      plots/*.py              Step 6 (licensed only)   synthetic/verify_synthetic.jl
      main figures, Table 1   06_generate_public_      85 invariant checks over the
                              checkpoints.jl →         full synthetic run
                              public_data/checkpoints/
                                      │
                                      ▼
                              notebooks/ verify the released checkpoints and
                              trace the Step 4 Leontief calculation
```

The runner `run_all.jl` executes Steps 1–5 and includes Step 0 in synthetic
mode. Run Step 6 separately with licensed inputs. Step 4 writes checkpoints
11–14 and Step 6 writes 01–10 and 15. See the
[pipeline guide](replication/README.md#pipeline-structure).

## Requirements

- **Julia 1.5.4**; exact package versions are locked by
  `replication/Project.toml` and `replication/Manifest.toml`
- **Python 3.9+** with the packages in `replication/requirements.txt`
- ~40 GB RAM for the licensed workflow. The synthetic 265 × 265 fixture
  runs on an ordinary laptop

## Data access

For the licensed workflow, obtain CDP, IEA and FactSet data from their providers.
Access to the authors' EMRIO and DEIO matrices requires permission from all
relevant data providers under [Katafuchi et al. (2025)](https://doi.org/10.1038/s41467-025-66083-2).
A FactSet licence alone is insufficient. See
[`ACCESS.md`](replication/public_data/ACCESS.md) for requests and
[`replication/DATA_ROOT_DEPENDENCIES.md`](replication/DATA_ROOT_DEPENDENCIES.md)
and [`replication/DATA_DEPENDENCIES.md`](replication/DATA_DEPENDENCIES.md)
for the full list of required files.

A redistribution-reviewed bundle of public inputs, component licences,
provenance, access instructions, checksums and leakage-audit tooling is provided
in [`replication/public_data/`](replication/public_data/). Its public-safe
aggregate [`checkpoints/`](replication/public_data/checkpoints/) allow inspection
of intermediate pipeline state without access to proprietary raw data.
For Table 2, checkpoint 08 gives the industry rows and checkpoint 04 gives
the overall shares across 5,095 segments, including 14 in agriculture.
The Scope 1, 2 and 3 shares are 31.0%, 5.5% and 63.6%, respectively.

The repository also includes a zero-proprietary-content synthetic generator,
a documented reference EMRIO construction step, and an invariant verifier. The
generator emits fictional node accounts, sector margins, and five classes of raw
firm-link records; `run_all.jl` assembles those records into `nt_EMRIO` before
running the unchanged analytical Steps 1–5. The schema is documented in
[`replication/synthetic/SCHEMA.md`](replication/synthetic/SCHEMA.md).

## Licensed-data quick start

```bash
cd replication/
julia --project=. -e 'using Pkg; Pkg.instantiate()'
export SCOPE3_BASE_PATH=/path/to/this/repo
export SCOPE3_DATA_ROOT=/path/to/data
julia --project=. run_all.jl
```

## Synthetic-data quick start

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

This run validates raw-record-to-results workflow executability on a synthetic
scale. It neither reproduces the paper's numerical results nor recreates the
restricted production EMRIO construction system. See
[`replication/README.md`](replication/README.md) for details.

## Citation

Please cite the article and the archived software version,
[doi:10.5281/zenodo.25519177](https://doi.org/10.5281/zenodo.25519177).
The [checkpoint guide](replication/public_data/checkpoints/README.md)
describes the point estimates and the holdout intervals.

## License

The code in this repository is released under the [MIT License](LICENSE).
The datasets under `replication/public_data/` carry their own component
licences — see
[`replication/public_data/LICENSES/`](replication/public_data/LICENSES/) and
the per-file licence column in
[`replication/public_data/MANIFEST.csv`](replication/public_data/MANIFEST.csv).
