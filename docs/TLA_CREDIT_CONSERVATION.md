# TLA+ model — credit-note conservation and over-credit bound

`WER-29` requires that a credit note's totals reuse the invoice line arithmetic
(subtotal = sum of line nets, tax = sum of line taxes, total = subtotal + tax in minor
units), that the cumulative gross credited against one invoice never exceeds that
invoice's gross, and that an over-credit fails `OverCredit` while a refused credit
records nothing. This model gives that contract a finite state-machine check against an
independent arithmetic oracle.

`specs/weregild_credit_conservation.tla` models `weregild/credit.blood`:

- `CreditNote.totals` recomputes subtotal, tax and total from the note lines;
- `CreditLedger.apply` looks up the idempotency key first: a used key replays its
  recorded note with no state change;
- a fresh key applies an issued positive note only while its cumulative credited gross
  stays at or below the invoice's gross, appending one journal entry and updating the
  credited amount; a note that would cross the gross fails `OverCredit` and records
  nothing.

The finite abstraction has two invoices with gross caps 4 and 3 minor units, four credit
notes (totals 2, 3, 3 and 4 across two lines each in the line-list form), and a journal
bounded to four entries. Each step records the previous `(credited, journal)` snapshot,
the attempted note id and the outcome (`Applied`, `Replayed`, `OverCredit` or `Full`).
The implementation sums line nets and line taxes recursively and adds them; the
independent oracle sums each line's `net + tax` and all line taxes separately, then
derives subtotal. `WrongOracle` adds one to the oracle total, so `OracleAgreement` is
not an identity copy.

## Invariants checked (main config)

- `TypeOk`: state domains, bounded journal and outcome set.
- `NoteConservation`: total = subtotal + tax for every note.
- `OracleAgreement`: implementation subtotal, tax and total equal the independent
  oracle for every note.
- `Bound`: cumulative credited per invoice never exceeds that invoice's true gross.
- `JournalConsistent`: credited per invoice equals the sum of its journal note totals.
- `NoDuplicateKeys`: an idempotency key appears at most once in the journal.
- `OverCreditNoChange`: an `OverCredit` outcome leaves credited and journal unchanged.
- `ReplayNoChange`: a replayed key leaves credited and journal unchanged.
- `FullNoChange`: a full journal leaves credited and journal unchanged.
- `OverCreditMeans`: an `OverCredit` outcome corresponds to an attempt that crossed the
  invoice's gross.

| File | Role |
| --- | --- |
| `specs/weregild_credit_conservation.tla` | model: note arithmetic, ledger step, oracle, WER-29 invariants |
| `specs/weregild_credit_conservation.cfg` | main config: all invariants and oracle agreement |
| `specs/weregild_credit_conservation-mutant-allow-over-credit.cfg` | mutant: accept a credit past the gross bound — must fail |
| `specs/weregild_credit_conservation-mutant-bound-off-by-one.cfg` | mutant: cumulative bound accepts gross + 1 — must fail |
| `specs/weregild_credit_conservation-mutant-record-on-failure.cfg` | mutant: a refused credit appends a journal entry — must fail |
| `specs/weregild_credit_conservation-mutant-duplicate-credit.cfg` | mutant: a repeated key credits again — must fail |
| `specs/weregild_credit_conservation-mutant-tax-not-summed.cfg` | mutant: tax is 0 instead of the line tax sum — must fail |
| `specs/weregild_credit_conservation-mutant-wrong-oracle.cfg` | mutant: the oracle is off by one — must fail |
| `tools/tla_credit_conservation.sh` | gate: runs all seven configs, checks expected verdicts, docs, proof JSON and the WER-29 mechanism note |
| `proof/tla_credit_conservation.json` | gate record |

## Run

```sh
./tools/tla_credit_conservation.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). TLC exits 12 on an invariant violation. It fails on zero work, requires
`INVARIANT Inv` in every config, and requires `docs/TLA_CREDIT_CONSERVATION.md`,
`proof/tla_credit_conservation.json` and the `inv.toml` WER-29 mechanism note citing the
model and the gate. It also self-tests that the zero-work and missing-INVARIANT guards
fail.

## Results (2027-01-01, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_credit_conservation.cfg` | no error | 133 / 33 |
| `weregild_credit_conservation-mutant-allow-over-credit.cfg` | `Inv` violated (expected) | 5 / 5 |
| `weregild_credit_conservation-mutant-bound-off-by-one.cfg` | `Inv` violated (expected) | 5 / 5 |
| `weregild_credit_conservation-mutant-record-on-failure.cfg` | `Inv` violated (expected) | 5 / 5 |
| `weregild_credit_conservation-mutant-duplicate-credit.cfg` | `Inv` violated (expected) | 6 / 6 |
| `weregild_credit_conservation-mutant-tax-not-summed.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_credit_conservation-mutant-wrong-oracle.cfg` | `Inv` violated (expected) | 1 / 1 |

No new implementation defect was found; the credit-note arithmetic, the cumulative gross
bound and the refusal no-change rule hold on this finite domain. The mutants pin the
gross bound, the off-by-one edge, failed-credit recording, duplicate-key crediting, tax
summation and the non-identity oracle.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of the credit
  note and ledger bookkeeping; decimal rounding and `CreditLedger.from_parts` validation
  remain covered by the SMT proofs and tests.
- **Small domain.** Two invoices, four notes, gross caps 4 and 3 minor units and a
  four-entry journal; this is a bounded exhaustive check, not a proof for arbitrary
  ledgers.
- **NotIssued / NonPositiveCredit / GrossMismatch.** Those refusals are covered by the
  typed-catch tests and the existing ledger model; this model focuses on conservation,
  the gross bound and OverCredit.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
