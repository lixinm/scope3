# Public-data leakage audit

- Audit date (UTC): 2026-12-22
- Result: **PASS**
- Data files scanned: 22
- Tables/worksheets scanned: 29
- Non-missing cells/tokens scanned: 216150
- Restricted source files hash-compared: 13

| Test | Findings |
|---|---:|
| Forbidden company/name/provenance columns | 0 |
| FactSet-format entity identifiers | 0 |
| ISIN-format identifiers | 0 |
| IEA six-key raw schemas | 0 |
| CDP-like schemas | 0 |
| Explicitly excluded filenames | 0 |
| Byte-identical matches to restricted inputs | 0 |

The scan covers every CSV, JSON/TXT data file and XLSX worksheet under
`sources/` and `checkpoints/`. Identifier checks use the FactSet entity-ID
shape and the ISO 6166 ISIN shape. The hash comparison is performed only
when the authors' source tree is available; its count is reported above.
