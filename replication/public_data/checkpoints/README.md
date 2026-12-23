# Public EMRIO Checkpoint Tables

Step 4 generates checkpoints 11–14. Step 6 generates 01–10 and 15.
The tables contain only aggregate results.
They are intended for `replication/notebooks/verify_actual_emrio_checkpoints.ipynb` and `replication/notebooks/trace_step4_leontief_scope23.ipynb`.

The complete release boundary and scan evidence are in `../PROVENANCE.md`,
`../ACCESS.md`, and `../AUDIT_LOG.md`.

The checkpoint tables do not contain firm identifiers, segment identifiers,
company names, ISINs, CDP account fields, FactSet keys, or reversible matrix
data. Country/SIC tables apply small-cell suppression; rows with unsafe small
counts are either combined into a suppressed bucket or omitted when a safe
aggregate bucket cannot be formed. For binary reported--benchmark indicators,
secondary subgroup counts and shares are masked when either nonzero side of the
binary split is at or below the small-cell threshold.

## Results in the paper

For Table 2, use the ten EMRIO rows in 08 and sum the emissions in 04
across all cells before calculating the overall percentages. This gives
5,095 segments, including 14 in agriculture. Scope 3 accounts for 63.6%.

## Checking the results

From the repository root, run `python replication/test/checkpoints.py`.
It verifies the current point estimates, reported interval values, distribution
counts and notebook inputs. Use `--require-same-run` for analyses that require
intervals generated with the current estimates.

To reuse the reported intervals in a licensed Step 6 run, pass the directory
containing the released checkpoint CSVs to
`06_generate_public_checkpoints.jl --reported-holdouts DIR`. The script
verifies the SHA-256 digests of both holdout summaries. For a new simulation, set
`SCOPE3_UNCERTAINTY_PATH` to the directory with matching total and company
draw files and omit that option. Step 6 checks the baselines and all 30
aggregate ratios. Rerun the notebooks after changing the inputs.

## Files

- `01_sector_emissions_by_country_sic.csv` — country/sector-prefix aggregate sector emissions from the Step 1 output.
- `02_scope1_allocation_summary_by_country_sic.csv` — country/SIC aggregate Scope 1 allocation summaries from segment-level private outputs.
- `03_emrio_aggregation_diagnostics.csv` — aggregate diagnostics including matched companies and the count with Scope 3 above half of total emissions.
- `04_scope23_by_country_sic.csv` — country/SIC Scope totals and shares. For the overall shares, sum each Scope across all rows, including the pooled small cells, then divide by the combined total.
- `05_reported_benchmark_by_country.csv` — country-level reported-vs-benchmark aggregate comparison with small countries combined.
- `06_reported_benchmark_by_sic.csv` — SIC-level reported-vs-benchmark aggregate comparison, omitting unsafe small SIC cells.
- `07_estimator_definitions_summary.csv` — headline estimator and alternative firm-ratio summaries.
- `08_open_mrio_sic_comparison.csv` — Scope shares by SIC division. For EMRIO, `n_sectors` counts the segment records used in Figures 4 and 5. For EXIOBASE and GLORIA it counts mapped sectors. The diamonds in Figures 4 and 5 use the EXIOBASE shares.
- `09_uncertainty_summary.csv` — holdout baselines (`point_estimate_original`) and the 90% and 95% uncertainty intervals.
- `10_representativeness_summary.csv` — emissions coverage for both groups. Each numerator sums company Scope 1+2+3 and each denominator is global EMRIO Scope 1+2+3. Gross output is a separate measure.
- `11_step4_loaded_objects.csv` — dimensions and release status for objects loaded by the actual Step 4 run.
- `12_step4_matrix_construction.csv` — public-safe diagnostics for `T_agg`, `A`, `I_EMRIO`, and `I - A`; no matrix entries or nonzero-value quantiles are released.
- `13_step4_leontief_inverse_trace.csv` — stage-by-stage public trace of inverse, multiplier, energy-vector, and Scope propagation diagnostics.
- `14_step4_scope23_equation_checks.csv` — aggregate equation checks for Scope 2+3, Scope 2, Scope 3, negative-value counts, and deterministic inverse residual checks.
- `15_mc_company_interval_distribution.csv` — median relative half-width of company-level 95% intervals and company counts by threshold.

## Not Included

The public checkpoint directory does not include raw `<DATA_ROOT>` inputs, firm-level
comparison tables, segment-level rows, company-name tables, or reversible JLD2
intermediate objects. Access to the retained inputs requires the
[licences and provider permissions](../ACCESS.md).

The 30 transaction-link holdout draws were generated with the restricted EMRIO
construction system, which this package does not include. The intervals use
the original holdout baselines (`point_estimate_original` in checkpoint 09).
We could not reconstruct the exact Julia and package versions used for that
experiment.
