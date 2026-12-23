# Public EMRIO checkpoint notebooks

Both notebooks use the [aggregate checkpoint tables](../public_data/checkpoints/).
Their saved outputs can be viewed on GitHub without licensed inputs.

- [EMRIO checkpoints](verify_actual_emrio_checkpoints.ipynb) covers sector
  emissions, Scope 1 allocation, Scope 2 and 3, reported emissions and
  benchmarks, uncertainty intervals and sample coverage.
- [Step 4 trace](trace_step4_leontief_scope23.ipynb) follows the calculation
  from the Step 3 matrix dimensions through the Leontief inverse, multiplier
  diagnostics and Scope 2 and 3 decomposition.

## Run locally

From the `replication/` directory, install the Python dependencies and open
the notebook you want to inspect.

```bash
python -m pip install -r requirements.txt
jupyter notebook notebooks/verify_actual_emrio_checkpoints.ipynb
jupyter notebook notebooks/trace_step4_leontief_scope23.ipynb
```

The final cells check the published tables for restricted identifiers,
local paths and invalid numeric values. Each notebook records a SHA-256
digest of its CSV inputs. See the [public data audit](../public_data/AUDIT_LOG.md)
for checks across the full release.
