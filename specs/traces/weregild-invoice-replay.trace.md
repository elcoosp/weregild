# TLC counterexample: weregild-invoice-replay

- Model: `specs/weregild_invoice_idempotency.tla`
- Config: `specs/weregild_invoice_idempotency-mutant-replay.cfg`
- Violated invariant: `Inv` — `Error: Invariant Inv is violated.`
- Steps: 2
- Generated from a TLC counterexample by `tools/tla/trace.sh` (sTLA+ v1.14.0 / TLC 2026.12.16).

| # | Action | Parameters | Changed variables (before -> after) |
|---|---|---|---|
| 1 | `Apply` | k = k1, c = Issue | `journal`: `[]` -> `[{"key": "k1", "status": "Issued"}]`; `lastKey`: `"none"` -> `"k1"`; `lastResult`: `"init"` -> `"applied"`; `lastStatus`: `"none"` -> `"Issued"`; `status`: `"Draft"` -> `"Issued"` |
| 2 | `Apply` | k = k1, c = Pay | `journal`: `[{"key": "k1", "status": "Issued"}]` -> `[{"key": "k1", "status": "Issued"}, {"key": "k1", "status": "Paid"}]`; `lastStatus`: `"Issued"` -> `"Paid"`; `preJournal`: `[]` -> `[{"key": "k1", "status": "Issued"}]`; `preStatus`: `"Draft"` -> `"Issued"`; `status`: `"Issued"` -> `"Paid"` |
