# Public data bundle

This directory is the public, redistribution-reviewed companion to the licensed
replication workflow. It combines seven source/reference files that can be
released safely with the existing aggregate checkpoints. It does **not** contain
CDP responses, IEA energy-balance observations, FactSet records, company names,
company identifiers, the enterprise MRIO transaction matrix, or reversible
firm-level joins.

## Contents

```
public_data/
├── sources/                 Seven redistributable source/reference files
├── checkpoints/             Public-safe aggregate computational checkpoints
├── LICENSES/                Licence texts and component licence map
├── MANIFEST.csv             Source, version, transformation, bytes and SHA-256
├── PROVENANCE.md            Sources and redistribution conditions for both input directories
├── ACCESS.md                Exact routes for inputs that cannot be redistributed
├── AUDIT_LOG.md             Public data audit results
├── build_public_data.jl     Deterministic build from the authors' retained inputs
├── verify_public_data.jl    Manifest/inventory/hash verifier
└── audit_public_data.jl     Schema, identifier and restricted-hash leakage audit
```

The component licences differ. Read `LICENSES/README.md` and the `license`
columns in `MANIFEST.csv`; no blanket licence is asserted for the whole bundle.

## Verify a downloaded bundle

From the repository root:

```bash
julia --project=replication replication/public_data/verify_public_data.jl
julia --project=replication replication/public_data/audit_public_data.jl
```

The second command can run without licensed data. When the authors' source tree
is present, it additionally compares every released/checkpoint file hash against
all explicitly excluded `BASE_PATH` inputs.

## Rebuild as a data custodian

Only a user already entitled to the retained inputs should run the build:

```bash
export SCOPE3_SOURCE_BASE_PATH=/absolute/path/to/source-tree
julia --project=replication replication/public_data/build_public_data.jl
julia --project=replication replication/public_data/verify_public_data.jl
julia --project=replication replication/public_data/audit_public_data.jl
```

The source tree must contain `data/` in the layout listed in `PROVENANCE.md`.
`build_public_data.jl` copies only approved files, strips the EPA/FactSet working
table to `GHGRP_ID,GHG_type,g_f`, converts the SIC JLD2 table to inspectable CSV,
and rewrites `MANIFEST.csv` with current byte counts and SHA-256 values.

The source metadata lack acquisition dates. The manifest marks them as
`not recorded` and lists file modification times separately.

## Reproducibility boundary

- The public sources and checkpoints support inspection, attribution, checksum
  verification, and the checkpoint notebooks.
- The synthetic fixture under `../synthetic/` executes the full pipeline without
  proprietary content and tests computational invariants; it does not reproduce
  the paper's estimates.
- Exact reproduction requires the retained inputs and permission from all
  relevant providers for EMRIO and DEIO, as described in [ACCESS.md](ACCESS.md).
