# TLA+ model — settlement, cascade and refunds

`WER-34`, `WER-36` and `WER-38` cover how payments settle invoices, cascade across them and
get refunded. This model gives the settlement core a finite state-machine check against a
structurally independent oracle.

`specs/weregild_settlement.tla` models `weregild/reconcile.blood`:

- `Pay(p, ref)` applies a payment `p` first to the invoice its reference names (0 means no
  reference), up to that invoice's outstanding balance, and cascades the remainder over the
  invoices in order, each step capped by the invoice's outstanding balance;
- `Refund(i, r)` reduces the paid amount of invoice `i` by `r`, allowed only when the paid
  amount covers it.

The finite abstraction has two invoices with gross 4 and 3 minor units, payments 1..4,
refunds 1..3, references in {none, 1, 2} and at most four operations.

The oracle lives in its own `(* ORACLE-BEGIN *)` / `(* ORACLE-END *)` block and is
structurally independent: it owns its invoice set (`OInv`), its unary gross table
(`OGross1`, `OGross2`, `OGross`), its capped take (`ORoom`, `OTake`), its reference-first
cascade (`OPayStep`, `OAfterPay`) and its refund rule (`OAfterRefund`), plus an agreement
predicate (`OAgrees`). It calls no implementation helper, reads no implementation state,
uses no mutant flag, and contains neither `\div` nor `%`. `OracleAgreement` compares the
implementation balances with the balances the oracle recomputes from the same operation
inputs, so the reference-first distribution itself is checked rather than mirrored.

| File | Role |
| --- | --- |
| `specs/weregild_settlement.tla` | model: paid balances, reference-first cascade, refunds, bounds, ORACLE block, `Inv` |
| `specs/weregild_settlement.cfg` | main config: both guards enabled, bounds and oracle agreement |
| `specs/weregild_settlement-mutant-over-settle.cfg` | mutant: apply a payment without the outstanding cap — must fail |
| `specs/weregild_settlement-mutant-over-refund.cfg` | mutant: refund more than was paid — must fail |
| `specs/weregild_settlement-mutant-ignore-reference.cfg` | mutant: ignore the named reference, always cascade from invoice 1 — bounds hold, only oracle agreement catches it — must fail |
| `specs/weregild_settlement-mutant-wrong-cascade-order.cfg` | mutant: cascade invoices 2 then 1 — bounds hold, only oracle agreement catches it — must fail |
| `specs/weregild_settlement-mutant-drop-remainder.cfg` | mutant: stop cascading after invoice 1, dropping any remainder — bounds hold, only oracle agreement catches it — must fail |
| `tools/tla_settlement.sh` | gate: runs all six configs, checks expected verdicts, docs, proof JSON, the WER-34 mechanism note, and self-tests oracle independence and load-bearing |
| `proof/tla_settlement.json` | gate record |

## Run

```sh
./tools/tla_settlement.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). TLC exits 12 on an invariant violation. It fails on zero work, requires
`INVARIANT Inv` in every config, and requires `docs/TLA_SETTLEMENT.md`,
`proof/tla_settlement.json` and the `inv.toml` WER-34 mechanism note citing the model and
the gate. It self-tests that the zero-work and missing-INVARIANT guards fail, that the
oracle-independence guard rejects a doctored oracle that calls an implementation helper,
and that `OracleAgreement` is load-bearing: the ignore-reference mutant fails with the
clause and model-checks clean once the clause is removed from `Inv`.

## Invariants checked (main config)

- `Bound`: `0 <= paid[i] <= gross(i)` for every invoice;
- `TotalBound`: `paid[1] + paid[2] <= gross(1) + gross(2)`;
- `OracleAgreement`: `paid` equals the independent oracle balances (`oPaid`) recomputed
  from the same operation inputs.

## Results (2027-01-02, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_settlement.cfg` | no error | 740 / 69 |
| `weregild_settlement-mutant-over-settle.cfg` | `Inv` violated (expected) | 13 / 9 |
| `weregild_settlement-mutant-over-refund.cfg` | `Inv` violated (expected) | 14 / 10 |
| `weregild_settlement-mutant-ignore-reference.cfg` | `Inv` violated (expected) | 10 / 6 |
| `weregild_settlement-mutant-wrong-cascade-order.cfg` | `Inv` violated (expected) | 2 / 2 |
| `weregild_settlement-mutant-drop-remainder.cfg` | `Inv` violated (expected) | 17 / 13 |

All five mutant runs exit 12 and print `Error: Invariant Inv is violated`. The three
cascade mutants all pass the bounds of the previous model (its HEAD model checks clean with
each of those defects injected: no error, 454/50, 740/69 and 740/69 states), so only the
oracle-agreement clause catches them.

## Scope and caveats

The model abstracts fees into the payment amounts (the fee computation itself is unit-tested
under `WER-38` and modelled by `proof/smt/wer38_settle_bound.smt2`), does not model the store
journal, `resume`, the `unapplied_minor` total, `refund`'s whole-prior-journal validation or
the `Draft`/`Paid`/`Void` and non-positive-gross filtering (all covered by the WER-34/36
tests), and uses two invoices and four operations, so it is a bounded check of the guard
structure rather than an unbounded proof. `TotalBound` follows from `Bound`; it is kept as a
readable statement of the aggregate ceiling. `docs/TLA_MODEL.md` and
`docs/TLA_CREDIT_LEDGER.md` cover the invoice-idempotency and credit-ledger models.
