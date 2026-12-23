# Emissions and reference inputs

The licensed workflow uses 19 files under `SCOPE3_BASE_PATH/data/`
(approximately 92 MB). Paths below are relative to `SCOPE3_BASE_PATH`.
The [external data inventory](DATA_ROOT_DEPENDENCIES.md) lists the EMRIO,
DEIO and FactSet files separately.

## CDP — Carbon Disclosure Project (SI S2.1)

| File | Size | Loaded by | Description |
|------|------|-----------|-------------|
| `data/GHG/GHG_CDP/g_CDP.csv` | 1.1 MB | `lib/load_emissions_data.jl` → `load_cdp_data()` | Company-level Scope 1 emissions |
| `data/GHG/GHG_CDP/subr_gS1_CDP.csv` | 2.0 MB | `lib/load_emissions_data.jl` → `load_cdp_data()` | Regional Scope 1 breakdown |
| `data/GHG/GHG_CDP/subr_gS2_CDP.csv` | 2.3 MB | `lib/load_emissions_data.jl` → `load_cdp_data()` | Regional Scope 2 breakdown |
| `data/GHG/GHG_CDP/g_CDP_S3.csv` | 60 KB | `lib/load_emissions_data.jl` → `load_cdp_data()` | Company-level Scope 3 emissions |
| `data/GHG/GHG_CDP/g_CDP_S3_upstream.csv` | 1.6 MB | `lib/figure_data.jl` | CDP Scope 3 upstream categories (Step 5) |

## IEA — International Energy Agency (SI S1.1)

| File | Size | Loaded by | Description |
|------|------|-----------|-------------|
| `data/GHG/IEA/IEA_all.csv` | 82 MB | `lib/load_emissions_data.jl` → `load_iea_data()` | IEA World Energy Balances |
| `data/GHG/IEA/concordance_IEA_SIC.csv` | 139 KB | `lib/load_emissions_data.jl` → `load_iea_data()` | IEA flow-to-SIC concordance table |
| `data/GHG/IEA/energy_emission_factor.csv` | 3.3 KB | `lib/load_emissions_data.jl` → `load_iea_data()` | IPCC CO2 emission factors by product |

## EDGAR — Emissions Database for Global Atmospheric Research (SI S1.2)

| File | Size | Loaded by | Description |
|------|------|-----------|-------------|
| `data/GHG/Edgar/df_ipcc_sic.csv` | 28 KB | `lib/load_emissions_data.jl` → `load_edgar_data()` | IPCC code → SIC code concordance |
| `data/GHG/Edgar/df_non_CO2.csv` | 125 KB | `lib/load_emissions_data.jl` → `load_edgar_data()` | Non-CO2 GHG emissions (CH4, N2O, F-gases) by country/sector |
| `data/GHG/Edgar/df_EDGAR_CO2.csv` | 79 KB | `lib/load_emissions_data.jl` → `load_edgar_data()` | CO2 emissions by country/IPCC sector |

## EPA — U.S. Environmental Protection Agency (SI S2.3)

| File | Size | Loaded by | Description |
|------|------|-----------|-------------|
| `data/GHG/US/f_NAISC.xlsx` | 1.1 MB | `lib/scope1_epa.jl` | EPA facility NAICS codes |
| `data/GHG/US/g_EPA_f_2015.csv` | 586 KB | `lib/scope1_epa.jl` | EPA facility-level emissions (pre-matched to FactSet) |

## Japan MOE and 3EID (SI S2.2)

| File | Size | Loaded by | Description |
|------|------|-----------|-------------|
| `data/GHG/JPN_METI_2015_g_i.csv` | 54 KB | `lib/scope1_generate.jl` | Japan 3EID IO table with embedded GHG |
| `data/GHG/JPN_METI_2015_gS1.csv` | 421 KB | `lib/load_emissions_data.jl` → `load_meti_data()` | Japan MOE company-level Scope 1 emissions |

## Reference / Concordance

| File | Size | Loaded by | Description |
|------|------|-----------|-------------|
| `data/GHG_related/gistfile1.txt` | 222 KB | `lib/load_emissions_data.jl` → `load_iea_data()` | ISO 3-letter country code → country name dictionary |
| `data/tmp_files/bea_naics_2012_2017_concordance.csv` | 187 KB | `lib/scope1_epa.jl` | BEA-NAICS concordance (US public table) |
| `data/tmp_files/df_SIC_desc.jld2` | small | `lib/figure_data.jl` | SIC descriptions used by Step 5 |
| `data/for_app/p_SIC_mod.csv` | small | `lib/figure_data.jl` | Segment-level SIC overrides used by Step 5 |

## Usage by Pipeline Step

| Step | Script | Data sources loaded |
|------|--------|---------------------|
| Step 1 | `pipeline/01_sector_emissions.jl` | IEA, EDGAR and country codes |
| Step 2 | `pipeline/02_scope1_subsegments.jl` | IEA, CDP, EPA, BEA–NAICS, Japan 3EID and MOE |
| Step 3 | `pipeline/03_emrio_aggregate.jl` | IEA for rest-of-world emissions |
| Step 4 | `pipeline/04_scope23.jl` | Step 3 output and the Step 3 inputs if rebuilding the aggregate |
| Step 5 | `pipeline/05_figure_data.jl` | IEA, CDP, SIC descriptions and overrides |

## Public release treatment

The authoritative redistribution decision for all 19 inputs is recorded in
[`public_data/PROVENANCE.md`](public_data/PROVENANCE.md). Seven reviewed files are
included under [`public_data/sources/`](public_data/sources/), with bytes and
SHA-256 values in [`public_data/MANIFEST.csv`](public_data/MANIFEST.csv). Licensed,
no-derivatives, matched-company and licence-unclear inputs are not mirrored;
provider access and reconstruction instructions are in
[`public_data/ACCESS.md`](public_data/ACCESS.md).

The public bundle includes a two-column CSV derived from `df_SIC_desc.jld2`.
The retained `p_SIC_mod.csv` contains FactSet segment IDs and company names
and cannot be redistributed.
