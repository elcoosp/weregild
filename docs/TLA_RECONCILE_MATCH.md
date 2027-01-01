# TLA+ model — bank-statement reconciliation matching

`WER-33` covers bank-statement ingest and reconciliation: `reconcile` settles each `Issued`
invoice at most once, preferring an exact reference-and-amount match and then a unique amount
match, leaving ambiguous or unknown payments unmatched. This model gives the matching core a
finite state-machine check against an independent oracle.

`specs/weregild_reconcile_match.tla` models `weregild/reconcile.blood`:

- four invoices `A` and `B` (gross 4) and `C` and `D` (gross 7); `A`, `B` and `C` are always
  `Issued` and `D` is `Issued`, `Draft`, `Paid` or `Void`;
- two payments in input order, each with a reference in `{"A", "B", "C", "D", "Z"}` and an
  amount in `{4, 7, 9}`;
- `ImplChoose` scans the invoices in order for an unused `Issued` invoice whose number equals
  the payment reference and whose gross equals the amount, otherwise accepts the unique
  unused `Issued` invoice whose gross equals the amount, otherwise leaves the payment
  unmatched; a settled invoice becomes used so each invoice settles at most once.

The independent oracle never calls an implementation predicate: `OracleExactSet` and
`OracleAmountSet` rebuild the candidate sets from `InvoiceNumbers`, `IssuedSet` and `GrossOf`
by set comprehension, and `OracleChoose` requires a non-empty exact set, then an amount set of
cardinality one, otherwise unmatched. `OracleAgreement` compares the implementation result
sequence with the oracle result sequence on every input, and the
`mutant-oracle-non-identity` config shows the oracle is not an identity copy. `Deterministic`
compares the implementation with a second scan order (reverse invoice scan, first exact
match).

The finite abstraction scans status of `D in {Issued, Draft, Paid, Void}`, both payment
references in `{"A","B","C","D","Z"}` and both payment amounts in `{4, 7, 9}` over 900 states.

| File | Role |
| --- | --- |
| `specs/weregild_reconcile_match.tla` | model: matching implementation, independent oracle and determinism scan |
| `specs/weregild_reconcile_match.cfg` | main config: issued-only, single-settlement, exact preference, ambiguity, unknown, oracle agreement, determinism |
| `specs/weregild_reconcile_match-mutant-amount-preferred-over-ref.cfg` | mutant: amount match preferred over the reference — must fail |
| `specs/weregild_reconcile_match-mutant-duplicate-invoice-settled.cfg` | mutant: an already-settled invoice settles again — must fail |
| `specs/weregild_reconcile_match-mutant-ambiguous-accepted.cfg` | mutant: an ambiguous amount match is accepted — must fail |
| `specs/weregild_reconcile_match-mutant-unknown-matched.cfg` | mutant: an unknown amount is matched — must fail |
| `specs/weregild_reconcile_match-mutant-non-issued-settled.cfg` | mutant: a non-issued invoice is settled — must fail |
| `specs/weregild_reconcile_match-mutant-oracle-non-identity.cfg` | mutant: the independent oracle is wrong — must fail |
| `tools/tla_reconcile_match.sh` | gate: runs all seven configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-33 mechanism note |
| `proof/tla_reconcile_match.json` | gate record |

## Run

```sh
./tools/tla_reconcile_match.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both guards, requires TLC exit 12 on each
invariant violation, and requires `docs/TLA_RECONCILE_MATCH.md`,
`proof/tla_reconcile_match.json` and the `inv.toml` WER-33 mechanism note citing the model
and the gate.

## Invariants checked (main config)

- `TypeOk`: finite state domains.
- `MatchedOnlyIssued`: every settled invoice is `Issued`.
- `EachInvoiceSettledAtMostOnce`: no invoice settles two payments.
- `EachPaymentAppliedAtMostOnce`: each payment settles at most one invoice.
- `ExactPreference`: when an unused `Issued` invoice with the reference and amount exists,
  the payment settles it.
- `AmbiguousUnmatched`: no exact match and several amount matches leaves the payment
  unmatched.
- `UnknownUnmatched`: no reference match and no amount match leaves the payment unmatched.
- `OracleAgreement`: implementation result equals the independent set-based oracle result.
- `Deterministic`: a second scan order yields the same result.

## Results

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_reconcile_match.cfg` | no error | 901 / 900 |
| `weregild_reconcile_match-mutant-amount-preferred-over-ref.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_reconcile_match-mutant-duplicate-invoice-settled.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_reconcile_match-mutant-ambiguous-accepted.cfg` | `Inv` violated (expected) | 9 / 9 |
| `weregild_reconcile_match-mutant-unknown-matched.cfg` | `Inv` violated (expected) | 41 / 41 |
| `weregild_reconcile_match-mutant-non-issued-settled.cfg` | `Inv` violated (expected) | 22 / 22 |
| `weregild_reconcile_match-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 1 / 1 |

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of
  `reconcile.reconcile`; the CSV parser, locale amount parse, calendar-date check and Blood
  code remain covered by `weregild/reconcile_tests.blood` and `proof/wer33_reconcile.json`.
- **Four invoices and a finite grid.** Four fixed invoices, two payments, bounded amounts and
  references; it is a bounded model check, not an unbounded proof over arbitrary statements.
- **`sTLA+` itself** is a compared translation of Java TLC, not a verified checker.
