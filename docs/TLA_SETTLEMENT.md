# TLA+ model — settlement, cascade and refunds

`WER-34`, `WER-36` and `WER-38` cover how payments settle invoices, cascade across them and
get refunded. This model gives the settlement core a finite state-machine check.

`specs/weregild_settlement.tla` models `weregild/reconcile.blood`:

- `Pay(p, ref)` applies a payment `p` first to the invoice its reference names (0 means no
  reference), up to that invoice's outstanding balance, and cascades the remainder over the
  invoices in order, each step capped by the invoice's outstanding balance;
- `Refund(i, r)` reduces the paid amount of invoice `i` by `r`, allowed only when the paid
  amount covers it.

The finite abstraction has two invoices with gross 4 and 3 minor units, payments 1..4,
refunds 1..3, references in {none, 1, 2} and at most four operations. The model checks:

- `Bound`: `0 <= paid[i] <= gross(i)` for every invoice;
- `TotalBound`: `paid[1] + paid[2] <= gross(1) + gross(2)`.

| File | Role |
| --- | --- |
| `specs/weregild_settlement.tla` | model: paid balances, reference-first cascade, refunds, bounds |
| `specs/weregild_settlement.cfg` | main config: both guards enabled |
| `specs/weregild_settlement-mutant-over-settle.cfg` | mutant: apply a payment without the outstanding cap — must fail |
| `specs/weregild_settlement-mutant-over-refund.cfg` | mutant: refund more than was paid — must fail |
| `tools/tla_settlement.sh` | gate: runs all three configs and checks expected verdicts |
| `proof/tla_settlement.json` | gate record |

## Run

```sh
./tools/tla_settlement.sh
```

The gate uses a pinned sTLA+ runner: `$TLC_SH` when set, else `tlc.sh` on `PATH`, else the
vendored copy at `tools/tla/tlc.sh`. The gate fails on zero work and requires
`INVARIANT Inv` in every config.

## Results (2026-12-31, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

- main: no error; 740 states generated, 69 distinct;
- mutant-over-settle: `Inv` violated as expected; 13 states generated, 9 distinct;
- mutant-over-refund: `Inv` violated as expected; 14 states generated, 10 distinct.

## Scope and caveats

The model abstracts fees into the payment amounts (the fee computation itself is unit-tested
under `WER-38` and modelled by `proof/smt/wer38_settle_bound.smt2`), does not model the store
journal, `resume`, the `unapplied_minor` total, `refund`'s whole-prior-journal validation or
the `Draft`/`Paid`/`Void` and non-positive-gross filtering (all covered by the WER-34/36
tests), and uses two invoices and four operations, so it is a bounded check of the guard
structure rather than an unbounded proof. `TotalBound` follows from `Bound`; it is kept as a
readable statement of the aggregate ceiling. `docs/TLA_MODEL.md` and
`docs/TLA_CREDIT_LEDGER.md` cover the invoice-idempotency and credit-ledger models.
