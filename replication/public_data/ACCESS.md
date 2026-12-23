# Access routes for non-redistributed inputs

The paths and versions below refer to the authors' 2015 analysis.

## Licensed and restricted inputs

| Provider/product actually used | Version/vintage | Licence/access type | Workflow use | How to obtain |
|---|---|---|---|---|
| IEA **World Energy Balances** | Retained extract covers 2001–2022. The pipeline uses 2015 observations. | Commercial user/institutional subscription under the [IEA Terms of Use for Non-CC Material](https://www.iea.org/terms/terms-of-use-for-non-cc-material) | Step 1: fuel/flow energy balances and rest-of-world emissions | Purchase an appropriate user/institutional licence from the [IEA data product page](https://www.iea.org/data-and-statistics/data-product/world-energy-balances). Reuse/publication questions go through the [IEA rights request](https://www.iea.org/terms/rights-requests). Preserve the delivered country/product/flow codes and 2015 observations. |
| CDP Climate Change Corporate Response Data and Full GHG Emissions Data | Pipeline target year 2015; retained working files include Scope 1/2, regional breakdowns, Scope 3 and category records. | Academic/institutional CDP data licence agreement | Steps 2, 3 and 5: disclosed emissions, allocation and reported benchmark | Apply through [CDP Request Data](https://www.cdp.net/en/request-data) and specify historic 2015 corporate-response/emissions fields. CDP licensing questions are directed by its terms to `license-data@cdp.net`. |
| FactSet Fundamentals/segments, Revere classifications, Supply Chain and Shipping entity mappings | 2015 analytical vintage; retained compiled segment file `nt_arranged_base_segment_20231210.jld2` and concordances listed below | Commercial institutional data-feed subscription; exact entitlements contract-specific | Steps 1–5 and construction of the enterprise MRIO/DEIO systems | Request institutional/academic access from [FactSet](https://insight.factset.com/resources/at-a-glance-factset-fundamental-datafeed) or `sales@factset.com`, explicitly including fundamentals, business segments, entity/security master, supply-chain relationships and any Revere/RBICS mappings required by the local preparation pipeline. |
| EMRIO and 71 country DEIO files | EMRIO `20240228`, DEIO `data_20240224`, base year 2015 | Author-constructed matrices; availability subject to the conditions in Katafuchi et al. (2025) | Steps 1–5: transactions, sector output, attributes and Leontief propagation | The availability of the EMRIO database is subject to the conditions specified in [Katafuchi et al. (2025)](https://doi.org/10.1038/s41467-025-66083-2): the data can be made available on request only if permission is obtained from all relevant data providers. A FactSet licence alone is insufficient. |

The EMRIO source data come from FactSet, Bloomberg, Bureau van Dijk, The Nihon
Keizai Shimbun, ManifestDB, Importers Databases and national statistical agencies.
Each provider determines access to its own data and the permitted uses.

Requests for access to the direct greenhouse gas emissions data compiled for
this study, for the purpose of verifying the results, should be sent to the
corresponding author, [Keiichiro Kanemoto](mailto:keiichiro.kanemoto@gmail.com).
Requests will be answered within four weeks. Access is subject to the applicable
licensing restrictions. The data may not be redistributed or used for other purposes.

The 76 files in the `DATA_ROOT` inventory include one EMRIO JLD2, 71 country DEIO JLD2s,
three FactSet security/entity concordances, and
`tmp/nt_arranged_base_segment_20231210.jld2`. Exact paths and the 71 ISO3 codes
are in `../DATA_ROOT_DEPENDENCIES.md`.

## Publicly obtainable but link-only inputs

| Input | Exact route and reconstruction note | Why it is not mirrored |
|---|---|---|
| EDGAR v7.0 (2022) CO2 | Download the 2015 country/sector source from the [EDGAR v7.0 (2022) GHG page](https://edgar.jrc.ec.europa.eu/index.php/dataset_ghg70), then apply the public `df_ipcc_sic.csv` mapping and the Step 1 code. | The page identifies the IEA-EDGAR CO2 component as CC BY-NC-ND 4.0; the retained CSV is a transformed extract. |
| IPCC stationary-combustion factors | Rebuild numeric factors from the [2006 IPCC Guidelines, Volume 2](https://www.ipcc-nggip.iges.or.jp/public/2006gl/vol2.html), then create the IEA-product crosswalk locally after obtaining IEA data. | Public IPCC factors can be cited, but the retained crosswalk embeds IEA product taxonomy. |
| Japan mandatory GHG reporting (SHK) | For pre-FY2021 historic data, use the [MOE/METI disclosure request page](https://policies.env.go.jp/earth/ghg-santeikohyo/request.html); newer releases are provided through the linked EEGS disclosure system. Request the 2015 facility/company fields used for Scope 1. | The authors' retained file adds company names and FactSet segment identifiers. |
| Japan 3EID | Download the applicable 2015 IO/environmental tables from the [NIES 3EID data page](https://www.cger.nies.go.jp/publications/report/d031/jpn/page/data_file.htm); direct questions to the contact listed by NIES (`contact-3eid` at the NIES domain). Rebuild `JPN_METI_2015_g_i.csv` using Step 1's sector schema. | No explicit permission covering bulk redistribution of the authors' processed table was located. |

## Public/open comparison databases

These are not needed by Steps 1–4, but they are needed for the open-MRIO
comparison reported in the paper.

| Database | Exact archive used | Integrity/access |
|---|---|---|
| EXIOBASE | v3.9.6, product-by-product, 2015: `IOT_2015_pxp.zip` | [Zenodo record 15689391](https://zenodo.org/records/15689391), DOI `10.5281/zenodo.15689391`; Zenodo/local MD5 `b24f0eb82cb46fc08b43f7dd08840ca6`; local SHA-256 `7eadd36e38bde4c43e3d279b542b9e4f18582221b0a12b3d777380397f1a78f9`. The record applies a customized derivative of CC-BY-NC-SA 4.0 for qualifying non-commercial academic use and lists `exiobase-support@googlegroups.com` for licence questions; it also restricts publication of raw data and coefficients. |
| GLORIA | Release 060, 2015: `GLORIA_MRIOs_60_2015.zip` and `GLORIA_SatelliteAccounts_060_2015.zip` | Register/download through the [IELab GLORIA resource](https://ielab.info/resources/gloria). Local SHA-256 values are `5fd471aefeef2f92ae4516066f8c34cd29d9c8d0ebcc25d332dce01485f76ae8` and `92a03fd2ab7858825958e83d87c9f89526d89e682dc16097d9ee6380bd46e3c9`. Release 060 states [CC BY-NC 3.0 AU](https://creativecommons.org/licenses/by-nc/3.0/au/); its release notes direct commercial-use requests to `t.wiedmann@unsw.edu.au`. |

## Public files already in this bundle

EDGAR non-CO2, EPA GHGRP facility/NAICS data, US government concordances/SIC
descriptions, and the REST Countries snapshot are included under `sources/`.
Their exact source pages, retained versions, transformations, component licences,
byte counts and hashes are in `MANIFEST.csv`.
