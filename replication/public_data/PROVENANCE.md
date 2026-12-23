# Provenance and redistribution decisions

## Scope and decision rules

The following categories describe how the files under `BASE_PATH/data`
and `DATA_ROOT` are handled in the public release.

- **P1 — redistributable:** copied or converted with attribution.
- **P2 — public-safe derivative:** released only after irreversible removal of
  names, commercial identifiers and match provenance.
- **P3 — link/rebuild only:** the upstream data are publicly obtainable, but the
  retained processed file has unclear redistribution rights or embeds a
  restricted match/taxonomy.
- **P4 — restricted:** commercial, licensed, no-derivatives, or reversible
  company/transaction content; never included.

## Complete `BASE_PATH` inventory (19 files)

| Retained input | Class | Public-package action | Reason and pipeline use |
|---|---|---|---|
| `data/GHG/GHG_CDP/g_CDP.csv` | P4 | Excluded | CDP company Scope 1/2 disclosures with ISIN and FactSet IDs; Steps 2, 3 and 5 |
| `data/GHG/GHG_CDP/subr_gS1_CDP.csv` | P4 | Excluded | CDP regional Scope 1 with FactSet IDs; Step 2 |
| `data/GHG/GHG_CDP/subr_gS2_CDP.csv` | P4 | Excluded | CDP regional Scope 2 with FactSet IDs; Step 2 |
| `data/GHG/GHG_CDP/g_CDP_S3.csv` | P4 | Excluded | CDP 2015 company Scope 3 with ISIN and FactSet IDs; Steps 3 and 5 |
| `data/GHG/GHG_CDP/g_CDP_S3_upstream.csv` | P4 | Excluded | CDP category-level records with company names/ISINs; Step 5 |
| `data/GHG/IEA/IEA_all.csv` | P4 | Excluded | World Energy Balances observations; IEA non-CC terms prohibit public redistribution of the database; Step 1 |
| `data/GHG/IEA/concordance_IEA_SIC.csv` | P4 | Excluded | Project mapping embeds IEA flow codes/descriptions at database scale; Step 1 |
| `data/GHG/IEA/energy_emission_factor.csv` | P3 | Link/rebuild from IPCC | Numeric factors trace to public IPCC guidance, but the retained table embeds the IEA product taxonomy/linkage; Step 1 |
| `data/GHG/Edgar/df_ipcc_sic.csv` | P1 | `sources/edgar/df_ipcc_sic.csv` | Project-authored IPCC-sector-to-SIC concordance; Step 1 |
| `data/GHG/Edgar/df_non_CO2.csv` | P1 | `sources/edgar/df_non_CO2.csv` | EDGAR v7.0 (2022) non-CO2 component, CC BY 4.0; Step 1 |
| `data/GHG/Edgar/df_EDGAR_CO2.csv` | P4 | Excluded/link to EDGAR | Retained transformed extract of the IEA-EDGAR CO2 component, which is CC BY-NC-ND 4.0; Step 1 |
| `data/GHG/US/f_NAISC.xlsx` | P1 | `sources/epa/f_NAISC.xlsx` | EPA GHGRP facility IDs and NAICS codes only, worksheets 2010–2017; Step 2 |
| `data/GHG/US/g_EPA_f_2015.csv` | P2 | `sources/epa/g_EPA_f_2015_public.csv` | Released as the unique sorted projection `GHGRP_ID,GHG_type,g_f`; facility names, FactSet IDs, company names and match provenance removed; Step 2 |
| `data/GHG/JPN_METI_2015_g_i.csv` | P3 | Link/rebuild from 3EID | Project sector table derived from Japan 3EID; no explicit bulk-redistribution grant was located; Step 1 |
| `data/GHG/JPN_METI_2015_gS1.csv` | P3 | Excluded/link to SHK | Public reporting source is obtainable, but retained file contains company names and matched FactSet segment IDs; Step 2 |
| `data/GHG_related/gistfile1.txt` | P1 | `sources/reference/gistfile1.txt` | REST Countries v2-style country metadata; loader uses country names and ISO alpha-3 codes; Step 1 |
| `data/tmp_files/bea_naics_2012_2017_concordance.csv` | P1 | `sources/reference/bea_naics_2012_2017_concordance.csv` | Project join of US government BEA/NAICS concordances; Step 2 |
| `data/tmp_files/df_SIC_desc.jld2` | P1 | `sources/reference/df_SIC_desc.csv` | 1987 SIC codes/descriptions converted from JLD2 to CSV; Step 5 |
| `data/for_app/p_SIC_mod.csv` | P4 | Excluded | Manual segment overrides containing FactSet segment IDs and entity names; Step 5 |

## Transformations in the public bundle

1. `g_EPA_f_2015_public.csv` selects only `GHGRP_ID`, `GHG_type`, and `g_f`,
   removes duplicate rows, and sorts by facility ID and gas type. The dropped
   fields are `Facility_name`, `FACTSET_ENTITY_ID`, `PROPER_NAME`, and
   `matching_source`.
2. `df_SIC_desc.csv` loads the `df_SIC_desc` object, selects `SIC_CODE` and
   `SIC_DESC`, removes duplicate rows, sorts by code, and writes plain CSV.
3. The remaining five files are copied byte-for-byte from the retained inputs.

Exact output hashes, bytes, source links, versions, licence labels, input mtimes
and pipeline consumers are in `MANIFEST.csv`. Acquisition dates were absent from
the retained metadata and are marked `not recorded`; filesystem mtimes are kept
only as labelled proxies.

## The 76 restricted files in `DATA_ROOT`

All 76 are P4 and excluded. They contain or derive from proprietary firm-level
financial, segment, supply-chain, shipping, entity and transaction data.

| Group | Count | Exact retained version/path pattern | Treatment |
|---|---:|---|---|
| Enterprise MRIO | 1 | `IO/EIO/EMRIO/2015/20240228.jld2` | Excluded. The 78,676 × 78,676 transaction matrix becomes 78,677 × 78,677 when `load_emrio.jl` adds the Rest of World account. |
| Country DEIO | 71 | `IO/EIO/DEIO/{ISO3}/2015/data_20240224.jld2` for the 71 countries listed in `../DATA_ROOT_DEPENDENCIES.md` | Excluded; derived country IO/SUT systems |
| FactSet entity concordances | 3 | `FactSet/Financial/ff_sec_entity.txt`, `FactSet/Shipping/sc_ship_sec_entity.txt`, `FactSet/Supplychain/ent_scr_sec_entity.txt` | Excluded; reversible security/entity mappings |
| Arranged segment database | 1 | `tmp/nt_arranged_base_segment_20231210.jld2` | Excluded; compiled FactSet segment and sales data |

The [external data inventory](../DATA_ROOT_DEPENDENCIES.md) lists the
71 countries, file selection rules and inputs used by each step. Public
checkpoints contain aggregates and diagnostics only.

## Sources and licence terms

| Source | Release conclusion | Authoritative basis |
|---|---|---|
| EDGAR v7.0 (2022) non-CO2 | Redistribute with attribution and change notice | EDGAR v7.0 (2022) identifies EU-owned material as CC BY 4.0 |
| IEA-EDGAR CO2 | Do not redistribute the processed extract | EDGAR identifies this component as CC BY-NC-ND 4.0 |
| US EPA GHGRP | Redistributable government data | EPA data licence states EPA-produced data are public domain by default under 17 USC 105 |
| BEA, Census, OSHA SIC | Redistributable government reference data | US federal government works; source links are in the manifest |
| REST Countries snapshot | Redistribute in source form with MPL text | Upstream repository states MPL 2.0; exact retained commit was not recorded |
| IEA World Energy Balances | No redistribution | [IEA non-CC terms](https://www.iea.org/terms/terms-of-use-for-non-cc-material) restrict public provision and extraction of more than insubstantial amounts |
| CDP and FactSet | No redistribution | Provider licences/contracts |
| EMRIO and DEIO | Access on request only with permission from all relevant providers | [Katafuchi et al. (2025)](https://doi.org/10.1038/s41467-025-66083-2) and [ACCESS.md](ACCESS.md) |
| Japan SHK/3EID | Link/rebuild only | Public access routes exist, but no explicit grant covering redistribution of the retained processed tables was found |

Use the provider's dataset acknowledgement: *EDGAR Community GHG Database,
version 7.0 (2022), European Commission, Joint Research Centre (Datasets)*,
together with the v7.0 page. The associated 2022 report is Crippa et al.,
EUR 31182 EN, DOI `10.2760/730164`, JRC130363.
