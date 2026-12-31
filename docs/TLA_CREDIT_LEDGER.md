# TLA+ model — credit ledger conservation and replay

`WER-29` and `WER-30` cover how a `CreditLedger` bounds and records credit notes. This model
gives the bookkeeping core an explicit finite state-machine check.

`specs/weregild_credit_ledger.tla` models `weregild/credit.blood`:

- `CreditLedger.apply` looks up the idempotency key first; an applied key replays its recorded
  note with no state change;
- a fresh key applies a positive note only when the invoice's cumulative credited gross stays
  at or below its gross cap, updating the credited amount and appending one journal entry;
- a refused credit records nothing.

The finite abstraction has two invoices with gross caps 4 and 3 minor units, two idempotency
keys, amounts 1..4, and a journal bounded to three entries. The model checks:

- `Bound`: credited[invoice] <= its true gross cap;
- `JournalConsistent`: credited[invoice] equals the sum of journal amounts for that invoice;
- `NoDuplicateKeys`: an idempotency key appears at most once in the journal.

| File | Role |
| --- | --- |
| `specs/weregild_credit_ledger.tla` | model: ledger state, apply/replay, conservation invariants |
| `specs/weregild_credit_ledger.cfg` | main config: all three rules enabled |
| `specs/weregild_credit_ledger-mutant-over-credit.cfg` | mutant: skip the cumulative gross bound — must fail |
| `specs/weregild_credit_ledger-mutant-duplicate-key.cfg` | mutant: append a repeated key — must fail |
| `specs/weregild_credit_ledger-mutant-wrong-sum.cfg` | mutant: replace credited instead of adding — must fail |
| `tools/tla_credit_ledger.sh` | gate: runs all four configs and checks expected verdicts |
| `proof/tla_credit_ledger.json` | gate record |

## Run

```sh
./tools/tla_credit_ledger.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). The gate fails on zero work and requires `INVARIANT Inv` in every config.

## Results (2026-12-31, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_credit_ledger.cfg` | no error | 1297 / 81 |
| `weregild_credit_ledger-mutant-over-credit.cfg` | `Inv` violated (expected) | 16 / 16 |
| `weregild_credit_ledger-mutant-duplicate-key.cfg` | `Inv` violated (expected) | 18 / 16 |
| `weregild_credit_ledger-mutant-wrong-sum.cfg` | `Inv` violated (expected) | 19 / 16 |

No new implementation defect was found; the credit ledger preserves the modelled bound,
journal conservation and key uniqueness on this finite domain. The mutants pin the gross
bound, idempotency replay and cumulative-sum rules.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of the credit
  ledger bookkeeping; it does not model decimal rounding, note totals, invoice line
  arithmetic, or `CreditLedger.from_parts` validation.
- **Small domain.** Two invoices, two keys, amounts 1..4 and a three-entry journal; this is a
  bounded exhaustive check, not a proof for arbitrary ledgers.
- **Counter and numbering.** `next_number` gap-free numbering and its failure at `u64::MAX`
  remain covered by the existing numbering tests and SMT proof.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
