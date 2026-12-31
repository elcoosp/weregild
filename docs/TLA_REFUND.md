# TLA+ model — refund ledger

`WER-36` covers settlement refunds: `reconcile.refund` lowers one settlement's paid amount and
raises its outstanding balance by the same amount, carries the unapplied total unchanged,
refuses an unknown invoice, a non-positive refund or a refund larger than was paid, and
`reconcile.refund_recorded` appends a refund record (invoice, amount, reason, date) to the
refund list while refusing the whole call on a failed refund or an invalid record. This
model gives the refund ledger — balances, outstanding and the record list — an explicit
finite state-machine check.

`specs/weregild_refund.tla` models `weregild/reconcile.blood`'s `refund` and
`refund_recorded`:

- `Refund(req, a, rs, dt)` is an accepted refund when `req` names a known invoice, `a` is
  at most that invoice's paid amount and the record list is not full: `paid[req]` drops by
  `a`, `outstanding[req]` rises by `a`, `unapplied` is carried, and a record
  `[inv, amt, reason, date]` is appended to `refunds`;
- a refused refund (unknown invoice `0`, an amount above `paid[req]`, or a full record
  list) leaves `paid`, `outstanding`, `unapplied` and `refunds` unchanged.

The finite abstraction starts from two fully paid invoices (gross 4 and 3 minor units,
`paid = gross`, `outstanding = 0`), a carried unapplied total of 2, refund requests over
invoice identifiers `{0, 1, 2}` with amounts 1..4, two reason tokens, one date token and a
refund record list bounded at three entries.

| File | Role |
| --- | --- |
| `specs/weregild_refund.tla` | model: paid, outstanding, unapplied, refund records, the WER-36 invariants |
| `specs/weregild_refund.cfg` | main config: refund guard and record append enabled |
| `specs/weregild_refund-mutant-nopaid.cfg` | mutant: a refund records without lowering paid — must fail |
| `specs/weregild_refund-mutant-negative.cfg` | mutant: a refund larger than paid is accepted — must fail |
| `specs/weregild_refund-mutant-record-on-fail.cfg` | mutant: a failed refund still appends a record — must fail |
| `specs/weregild_refund-mutant-nooutstanding.cfg` | mutant: a refund lowers paid without raising outstanding — must fail |
| `tools/tla_refund.sh` | gate: runs all five configs, checks expected verdicts, docs, proof JSON and the WER-36 mechanism note |
| `proof/tla_refund.json` | gate record |

## Run

```sh
./tools/tla_refund.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work, requires `INVARIANT Inv` in every config, and requires
`docs/TLA_REFUND.md`, `proof/tla_refund.json` and the `inv.toml` WER-36 mechanism note
citing the model and the gate.

## Invariants checked (main config)

- `Conservation`: `gross(i) = paid[i] + outstanding[i]` for every invoice.
- `RefundBound`: `0 <= paid[i] <= gross(i)` and `0 <= outstanding[i] <= gross(i)` — a
  refund never drives paid below zero or above gross.
- `MonotonicPaid`: an accepted refund never increases `paid`.
- `RecordConsistent`: for every invoice the sum of its recorded refund amounts equals
  `gross(i) - paid[i]` (the model starts from a fully paid invoice).
- `AppendOnly`: the refund list only grows and keeps every prior record unchanged.
- `FailedNoMutation`: a refused refund leaves `paid`, `outstanding`, `unapplied` and
  `refunds` unchanged.
- `UnappliedCarried`: the unapplied total is carried unchanged.
- `TypeOk`: state domains and the refund list length bound.

## Results (2026-12-31, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_refund.cfg` | no error | 43537 / 1814 |
| `weregild_refund-mutant-nopaid.cfg` | `Inv` violated (expected) | 3 / 3 |
| `weregild_refund-mutant-negative.cfg` | `Inv` violated (expected) | 13 / 10 |
| `weregild_refund-mutant-record-on-fail.cfg` | `Inv` violated (expected) | 2 / 2 |
| `weregild_refund-mutant-nooutstanding.cfg` | `Inv` violated (expected) | 3 / 3 |

Each mutant trips its intended property: no-pay trips `Conservation`, `MonotonicPaid` and
`RecordConsistent`; negative trips `RefundBound` and `Conservation`; record-on-fail trips
`FailedNoMutation` (and `RecordConsistent` for an over-refund); no-outstanding trips
`Conservation`.

No new implementation defect was found; the model confirms WER-36 and pins four plausible
regressions of the refund path and its record list.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of `refund`,
  `refund_recorded` and `RefundRecord`; the reason/date validation, the whole-prior-journal
  re-validation and the store persistence stay with the WER-36 tests and the
  `proof/wer36_refund.json` evidence.
- **Small domain.** Two invoices, a single starting state (fully paid), amounts 1..4, two
  reason tokens and a record list bound of 3; this is a bounded exhaustive check, not a
  proof for arbitrary journals.
- **Simplified reason/date domains.** Reason and date are fixed tokens rather than strings
  with the `rc_reason_ok` / `rc_date_ok` validation, which is unit-tested.
- **Sequential host.** One serialized host, matching `docs/LIMITS.md`'s no-concurrency
  contract; concurrent writers are outside the model.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
