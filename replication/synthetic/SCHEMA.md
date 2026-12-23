# Synthetic input schema

This document describes the external-data interface consumed by replication
Steps 0–5. It contains structure only: no proprietary values, identifiers,
company names, row-level examples, coefficient ranges, or licensed source
extracts.

The synthetic files are an interface-compatible structural twin for the
executed workflow. Fields that the pipeline never reads may be omitted from
large upstream JLD2 objects. The exact machine-readable contract is in
[`schemas.json`](schemas.json), and `verify_synthetic.jl` checks it against
every generated run.

## Scope and inventory

| Root | Full-data contract | Synthetic sources | After synthetic Step 0 |
|---|---:|---:|---:|
| `<BASE_PATH>` | 19 files | 19 files | 19 files |
| `<DATA_ROOT>` | 76 files | 16 files | 17 files |
| Total | 95 files | 35 files | 36 files |

The 16 synthetic `DATA_ROOT` sources include three country DEIO files
(`USA`, `JPN`, `DEU`), three entity concordances, the arranged segment base
and nine Step 0 construction files. Step 0 creates the
seventeenth file, the derived EMRIO JLD2. Paths, filename-selection patterns,
variable names, join keys, and all fields used by Steps 1–5 are preserved.

## `<BASE_PATH>` files

| Group | Files | Format | Required role |
|---|---:|---|---|
| CDP | 5 | CSV | Company Scope 1/2/3, regional splits, upstream categories |
| IEA | 3 | CSV | Energy balances, flow-to-SIC concordance, emission factors |
| EDGAR | 3 | CSV | IPCC-to-SIC mapping and CO2/non-CO2 totals |
| EPA | 2 | CSV + XLSX | Facility emissions and facility-to-NAICS mapping |
| Japan MOE and 3EID | 2 | CSV | Japan sector and subsegment Scope 1 |
| Reference | 4 | JSON + CSV + JLD2 | Country, BEA/NAICS, SIC descriptions, SIC overrides |

The precise ordered column lists and semantic types are in `schemas.json`.
CSV has no on-disk type metadata, so compatible parsers may infer a narrower
type. In particular, CDP `g_S2` can parse as either text or numeric; the loader
accepts both.

## `<DATA_ROOT>` interfaces

### Step 0 raw construction package

Directory:
`IO/EIO/EMRIO/2015/reference_inputs/`

| File | Role |
|---|---|
| `manifest.json` | Mandatory `synthetic_only=true` guard, version, method citation, parameters, and output filename |
| `node_accounts.csv` | Ordered NOS/OS subsegment accounts, output, value added, intermediate demand, imports, and downstream attributes |
| `sector_transactions.csv` | Balanced sector-level domestic and bilateral MRIO blocks that Step 0 must preserve |
| `b2b_revenue_percent.csv` | Category A: domestic B2B relationship with supplier revenue percentage |
| `b2b_binary.csv` | Category B: domestic B2B relationship with presence only |
| `bol_weight_hs_usd.csv` | Category C: international BoL with weight, HS code, and USD value |
| `bol_weight_only.csv` | Category D: international BoL with weight and HS code but no USD value |
| `bol_binary.csv` | Category E: international BoL relationship with presence only |
| `hs_unit_values.csv` | Synthetic HS-to-sector concordance and USD/kg conversion factors for Category D |

The ordered columns and semantic types are in `schemas.json`. These are public
schemas for the synthetic reference interface, not a representation or
redistribution of a vendor's delivery specification.

`pipeline/00_build_reference_emrio.jl` applies the following inspectable
construction contract:

1. convert Category A percentages to supplier-company transaction amounts;
2. use Category C USD values directly and convert Category D weights with the
   synthetic HS unit-value table;
3. expand numeric company links to compatible subsegment pairs and give those
   values precedence over binary relationships on every overlapping matrix
   cell; the synthetic fixture deliberately includes B2B and BoL overlaps so
   this rule is executed, not merely documented;
4. use Categories B and E only to open eligible NOS-to-NOS matrix cells;
5. use OS-related cells as the residual support, then apply constrained RAS in
   every country-sector block so supplier and customer margins, and the source
   sector MRIO total, are simultaneously preserved without negative flows;
6. append the RoW blocks and accounting residuals, validate the technical-
   coefficient safety bound, and save `nt_EMRIO` plus a construction audit.

For a numeric company link, expanded subsegment-pair weights are proportional
to the source sector-block value times supplier and customer output. Within a
sector block, supplier margins use node output and customer margins use domestic
intermediate demand or imports as appropriate. The synthetic prior gives an
eligible binary cell four times the weight of an OS-residual cell before RAS;
this fixture-only multiplier is declared in `manifest.json`.

The design follows the published concepts in Katafuchi et al., Supplementary
Methods S3, S8, and S9: numerical-over-binary precedence, NOS/OS residuals,
and sector-account constraints. It is intentionally a small reference
implementation for synthetic data. It does not reproduce the full production
preprocessing, source reconciliation, or negative-OS adjustment system. The
production methodology is documented in
[Katafuchi et al. (2025)](https://doi.org/10.1038/s41467-025-66083-2).

### EMRIO database

Pattern: `IO/EIO/EMRIO/2015/*.jld2`
Saved variables: `nt_EMRIO`, `reference_build_audit` (synthetic output only)

For the synthetic fixture this file does not exist after generation. It is
created only when Step 0 reads the raw construction package. Licensed-data runs
have no synthetic marker, skip Step 0, and continue to load their existing
production EMRIO.

The pipeline reads the transaction blocks, row/column output vectors, RoW
scalars, and five attribute tables. `att_q` and `att_qd` carry the common
company → segment → subsegment keys, country/sector identifiers, sales and
value-added fields, and deterministic row/column numbers.

The synthetic full matrix is assembled as:

~~~text
T_full = [ EMRIO_T    T_q_RoWd
           T_RoW_qd  T_RoW_RoWd ]
~~~

Step 0 checks both sides of the accounting identity:

- row output minus row transactions is positive final demand;
- column output minus column transactions is positive value added;
- all transactions are nonnegative;
- every column sum of the technical-coefficient matrix is below 0.6.

### Country IO files

Pattern: `IO/EIO/DEIO/{COUNTRY}/2015/data_*.jld2`
Saved variable: `nt_data_country_r`

Required fields are `IOT_SUT`, `C_i_j`, `C_i_sic`, `C_j_sic`,
`C_i_sic_col`, `C_j_sic_col`, `num_i`, `num_j`, `desc_i`, and `desc_j`.
The synthetic fixture uses eight sectors per country and identity
sector-to-SIC concordances, including electric utilities (SIC 4911) so that
the Scope 2 branch is non-degenerate.

### FactSet-style concordances

Patterns:

~~~text
FactSet/Financial/ff_sec_entity.txt
FactSet/Shipping/sc_ship_sec_entity.txt
FactSet/Supplychain/ent_scr_sec_entity.txt
~~~

Each is pipe-delimited with `FSYM_ID` and `FACTSET_ENTITY_ID`. All generated
IDs use overtly fictional `SYN####-E` / `SYN####-S` forms.

### Arranged segment base

Pattern: `tmp/nt_arranged_base_segment_*.jld2`
Saved variable: `nt_arranged_base_segment`

The two executed nested paths are
`industry_mapping.full` and
`segment.ff_segbus_af_watt_sales_va_conv_segment`. Their required columns are
listed in `schemas.json`.

## Cross-file keys and branch coverage

The same fictional keys are threaded through all files:

- `FACTSET_ENTITY_ID`
- `FACTSET_ENTITY_ID_SEGMENT`
- `FACTSET_ENTITY_ID_SEGMENT_SUB`
- `ISO_COUNTRY`
- `SECTOR_CODE`, `SIC_CODE`, `IPCC_CODE`
- IEA flow/product and EPA NAICS codes

The USA exercises EPA allocation Cases I, II, and III. Japan uses MOE data.
Germany exercises the generic CDP path. Deliberate CDP/EPA and CDP/MOE
overlaps test source precedence. Every country-sector has an Other Sources
node and an energy sector.

## What validation means

The synthetic fixture validates that the documented analytical workflow is
executable without licensed data. It does **not** reproduce, approximate, or
validate the numerical results reported in the paper.

`verify_synthetic.jl` checks:

1. exact source/derived inventories and all Step 0–5 schemas;
2. synthetic-only guards, fictional identities, and nonempty use of all five
   link categories;
3. the three numeric-link valuation identities and positive binary-link
   allocations;
4. preservation of every sector MRIO block and both constrained-RAS margins;
5. finite and nonnegative emissions;
6. Scope 2 + Scope 3 = Scope 2+3 row by row;
7. Leontief productivity and inverse residuals;
8. country-sector Scope 1 mass conservation;
9. CDP/EPA/MOE branches, cases, and precedence;
10. parsing all five figure tables and rendering three core PDFs.
