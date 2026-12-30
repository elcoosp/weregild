# TLA+ model — invoice-book idempotency

`WER-02` is proved by the exhaustive FSM and z3 SMT obligations. This TLA+ model gives the
same contract an explicit transition-system check over replay, failed commands, numbering and
cross-period `InvoiceBook.rebind`:

`specs/weregild_invoice_idempotency.tla` models one invoice status (Draft/Issued/Paid/Void), a
journal sequence of `{key, recorded_status}` entries over two keys, and the sequence counter.
Each action records the previous snapshot (`preStatus`, `preJournal`, `preSeq`) so the next
state can assert replay/failure/rebind behavior.

| File | Role |
| --- | --- |
| `specs/weregild_invoice_idempotency.tla` | model: `Apply`, `Rebind`, `NextNumber` and the WER-02 invariants |
| `specs/weregild_invoice_idempotency.cfg` | main config: replay lookup and journal preservation enabled |
| `specs/weregild_invoice_idempotency-mutant-replay.cfg` | mutant: replay lookup disabled (double-apply/duplicate journal entry) — must fail |
| `specs/weregild_invoice_idempotency-mutant-failed.cfg` | mutant: failed command records a journal entry — must fail |
| `specs/weregild_invoice_idempotency-mutant-rebind.cfg` | mutant: rebind drops the journal (historical cross-period F-1) — must fail |
| `tools/tla_idempotency.sh` | gate: runs all four configs and checks expected verdicts |
| `proof/tla_invoice_idempotency.json` | gate record |

## Run

```sh
./tools/tla_idempotency.sh
```

The gate uses the pinned sTLA+ release runner at
`~/.capy/artifacts/captain-bloody/scripts/tlc.sh` (override with `TLC_SH=...` or put `tlc.sh` on
`PATH`). The gate fails on zero work.

## Invariants checked (main config)

- `JournalUnique`: no two journal entries carry the same key.
- `ReplayStatusMatches`: a replay returns the recorded status.
- `ReplayNoMutation`: a replay leaves status, journal and sequence unchanged.
- `FailedNoMutation`: an invalid command records nothing and mutates nothing.
- `RebindPreserves`: rebind preserves the journal and sequence counter.
- `NumberStep`: `NextNumber` advances the counter by exactly one without touching the journal.
- `AppliedRecords`: a fresh applied command appends exactly one entry for its key and status.

## Results (2026-12-30, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_invoice_idempotency.cfg` | no error | 1757 / 236 |
| `weregild_invoice_idempotency-mutant-replay.cfg` | `Inv` violated (expected) | 11 / 11 |
| `weregild_invoice_idempotency-mutant-failed.cfg` | `Inv` violated (expected) | 3 / 3 |
| `weregild_invoice_idempotency-mutant-rebind.cfg` | `Inv` violated (expected) | 16 / 14 |

No new implementation defect was found; the model confirms WER-02 and pins three historical or
plausible regressions: replay lookup disabled, failed-command recording, and rebind dropping the
journal.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of `InvoiceBook.apply`,
  `rebind` and `next_number`; the real definitions are still covered by the FSM and SMT proofs.
- **No concurrent hosts.** `InvoiceBook` is a pure value; the model assumes one serialized host,
  matching `docs/LIMITS.md`'s no-concurrency-control contract.
- **Bounded keys/sequence.** Two keys, one bounded sequence step and a fixed valid invoice shape;
  larger histories are the exhaustive FSM and SMT obligations' domain.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
