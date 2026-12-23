# External data files

Set `SCOPE3_DATA_ROOT` to the root of the licensed inputs. The 2015 inventory
contains 76 files. The [access conditions](public_data/ACCESS.md) require
permission from all relevant providers for EMRIO and DEIO.

The separate [emissions and reference inputs](DATA_DEPENDENCIES.md) are
under `SCOPE3_BASE_PATH/data/`.

## Licensed data layout

| Input | Files | Path relative to `SCOPE3_DATA_ROOT` |
|---|---:|---|
| EMRIO | 1 | `IO/EIO/EMRIO/2015/20240228.jld2` |
| Country DEIO | 71 | `IO/EIO/DEIO/{COUNTRY}/2015/data_20240224.jld2` |
| FactSet financial entity mapping | 1 | `FactSet/Financial/ff_sec_entity.txt` |
| FactSet shipping entity mapping | 1 | `FactSet/Shipping/sc_ship_sec_entity.txt` |
| FactSet supply chain entity mapping | 1 | `FactSet/Supplychain/ent_scr_sec_entity.txt` |
| Arranged segment data | 1 | `tmp/nt_arranged_base_segment_20231210.jld2` |

The EMRIO country list comes from `nt_EMRIO.att_r.ISO_COUNTRY_r`. The 2015
DEIO directories use these ISO3 codes.

```text
ALB, ARM, AUS, AUT, AZE, BEL, BEN, BGR, BLR, BOL, BRA, CAN, CHE, CHL, CIV,
CMR, COL, CRI, CYP, CZE, DEU, DNK, DOM, ECU, ESP, EST, FIN, FRA, GBR, GEO,
GHA, GRC, HKG, HND, HRV, HUN, IND, IRL, ISR, ITA, JPN, KAZ, KOR, KWT, LBN,
LKA, LTU, LUX, LVA, MAR, MDG, MEX, MKD, MLT, NER, NLD, NOR, NZL, POL, PRT,
ROU, RUS, SEN, SGP, SVK, SVN, SWE, TUR, TWN, USA, ZAF
```

## Version selection

By default, [load_emrio.jl](lib/load_emrio.jl) selects the JLD2 file
with the highest numeric filename. Steps 1 and 2 use this default.
Steps 3–5 pass `EMRIO_VERSION` from [config.jl](config.jl) when loading
the matrix. Its default is `"auto"`.

The [file selection functions](lib/utils.jl) choose the highest numeric
suffix among `data_<number>.jld2` files in each DEIO directory and among
`nt_arranged_base_segment_<number>.jld2` files in `tmp/`. Use the versions
listed above to reproduce the 2015 analysis.

## How the scripts use these files

| Script or step | External inputs |
|---|---|
| [load_emrio.jl](lib/load_emrio.jl) | EMRIO and the arranged segment data, including the compiled industry mapping |
| [load_emissions_data.jl](lib/load_emissions_data.jl) | `load_segment_base()` reads the arranged segment file. The separate `load_sec_entity()` helper reads the three FactSet mappings. |
| [load_country_io.jl](lib/load_country_io.jl) | The DEIO file for each selected country |
| Steps 1 and 2 and their verification scripts | EMRIO, arranged segment data and country DEIO files |
| Steps 3 and 5 | EMRIO and arranged segment data |
| Step 4 | Country DEIO files for energy-sector identification, plus EMRIO and arranged segment data when rebuilding Step 3 |

Steps 1–5 use the compiled industry mapping. The three separate FactSet
mappings are part of the retained inventory and are only read when
`load_sec_entity()` is called. Step 4 verification compares output CSVs.

## Synthetic data

A [synthetic run](synthetic/SCHEMA.md) uses a separate directory containing
16 generated source files. Nine files in `IO/EIO/EMRIO/2015/reference_inputs/`
supply the manifest, node accounts, sector transactions, five link tables and
HS unit values. The manifest triggers [Step 0](pipeline/00_build_reference_emrio.jl)
to build the seventeenth file, the EMRIO matrix, before Steps 1–5.
