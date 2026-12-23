# Redistributable sources

| Directory | Contents | Release treatment |
|---|---|---|
| `edgar/` | EDGAR v7.0 (2022) non-CO2 extract; project IPCC-to-SIC concordance | CC BY 4.0 component plus project-authored arrangement |
| `epa/` | Public GHGRP facility-to-NAICS workbook; identifier-scrubbed 2015 emissions | US government public-domain data |
| `iea_public/` | Access and IPCC reconstruction note only | No IEA-coded data redistributed |
| `meti/` | SHK/3EID access and reconstruction note only | No retained Japan table redistributed |
| `reference/` | BEA/NAICS concordance, SIC descriptions, REST Countries snapshot | US government public-domain data or MPL 2.0 |

IEA and Japan MOE data files are excluded. These inputs are link-only or
licence-restricted and are documented in `../ACCESS.md`. In particular, the
IEA-EDGAR CO2 component is not included because the retained country-sector CSV
is a transformed extract of material carrying a no-derivatives condition.

`../MANIFEST.csv` is authoritative for filenames, hashes, provenance and
component licences.
