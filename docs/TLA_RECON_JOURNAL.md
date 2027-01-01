# TLA+ model — reconciliation journal persistence and resume

`WER-35` covers reconciliation journal persistence and resume: a `Reconciliation` saved
through the store reloads exactly, a resumable journal seeds each invoice's already-paid
amount before new payments are applied with the `WER-34` rules, and both paths refuse an
inconsistent or foreign journal. This model gives the journal persistence and resume core a
finite state-machine check against an independent oracle.

`specs/weregild_recon_journal.tla` models `weregild/reconcile.blood` and
`weregild.store/store.blood`:

- two invoices `A` (gross 4) and `B` (gross 7) carry `paid` and `outstanding` amounts and a
  carried `unapplied` total;
- `ImplSaveOk` refuses a settlement whose paid amount is outside `0..=gross`, so a journal is
  saved only from a consistent state;
- the stored document carries a currency code, an unapplied total, a row count and the
  `SETTLE` rows; `ImplLoadOk` refuses a document with no section, a foreign currency code, a
  count that disagrees with the rows, a paid amount outside `0..=gross`, an outstanding
  amount that is not `gross - paid`, or a duplicate row;
- `ImplResumeResult` validates the prior the same way, rejects a prior naming an absent
  invoice, a differing gross, a duplicate row or a paid amount outside `0..=gross`, seeds the
  prior paid amounts, then applies a positive payment with the reference-first `WER-34`
  cascade, starting unapplied at zero.

The finite abstraction scans prior paid `A in {0, 2, 4, -1, 5}` and `B in {0, 3, 7, -1, 8}`
(the negative and above-gross values are tampered priors), unapplied `{0, 2}`, payment
references `{"A", "B", "Z" (absent)}`, payment amounts `{-1, 0, 1, 3, 5}`, six document
tamper kinds plus none, and four prior kinds (`none`, `absent`, `gross-mismatch`,
`duplicate`) over 21,000 states.

The independent oracle never calls an implementation predicate: `ORowPaid` folds the prior
settlement rows, `OracleResume` computes the seeded capacities and the reference-first
allocation by direct arithmetic, `OracleLoad` re-derives the accepted document conditions
with set quantifiers, and `PriorOracle` independently re-derives prior validity so
`TamperedPriorRejected` compares resume acceptance against the oracle rather than against its
own validation predicate. `LoadOracleAgreement` and `ResumeOracleAgreement` compare
the implementation against the oracle, and the `mutant-oracle-non-identity` config shows the
oracle is not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_recon_journal.tla` | model: journal save/load, tamper refusal, resume and independent oracle |
| `specs/weregild_recon_journal.cfg` | main config: roundtrip, refusal, seeding, bounds, conservation and oracle agreement |
| `specs/weregild_recon_journal-mutant-tampered-paid-accepted.cfg` | mutant: load accepts paid above gross — must fail |
| `specs/weregild_recon_journal-mutant-duplicate-row-accepted.cfg` | mutant: load accepts duplicate rows — must fail |
| `specs/weregild_recon_journal-mutant-count-mismatch-accepted.cfg` | mutant: load accepts a count mismatch — must fail |
| `specs/weregild_recon_journal-mutant-outstanding-mismatch-accepted.cfg` | mutant: load accepts outstanding /= gross - paid — must fail |
| `specs/weregild_recon_journal-mutant-duplicate-prior-accepted.cfg` | mutant: resume accepts a duplicate prior row — must fail |
| `specs/weregild_recon_journal-mutant-resume-overwrites-paid.cfg` | mutant: resume ignores the prior paid seed — must fail |
| `specs/weregild_recon_journal-mutant-roundtrip-mismatch.cfg` | mutant: load corrupts the reloaded unapplied total — must fail |
| `specs/weregild_recon_journal-mutant-oracle-non-identity.cfg` | mutant: the independent oracle is off by one — must fail |
| `tools/tla_recon_journal.sh` | gate: runs all eight configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-35 mechanism note |
| `proof/tla_recon_journal.json` | gate record |

## Run

```sh
./tools/tla_recon_journal.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both guards, requires TLC exit 12 on each
invariant violation, and requires `docs/TLA_RECON_JOURNAL.md`, `proof/tla_recon_journal.json`
and the `inv.toml` WER-35 mechanism note citing the model and the gate.

## Invariants checked (main config)

- `RoundtripExact`: a valid saved journal reloads with the exact same number, gross, paid,
  outstanding and unapplied total.
- `TamperedRejected`: every tampered or foreign document (paid above gross, outstanding
  mismatch, count mismatch, foreign currency, duplicate row, missing section) is refused.
- `LoadedRowsBound`: every accepted loaded row has `0 <= paid <= gross` and
  `outstanding = gross - paid`.
- `LoadOracleAgreement`: load acceptance agrees with the independent document oracle.
- `TamperedPriorRejected`: resume acceptance equals the independent `PriorOracle`, so every
  inconsistent prior is refused.
- `ResumeSeedsPaid`: a resumable journal keeps the prior paid amount before applying the new
  payment.
- `ResumePaidBounds`: `0 <= resumed paid <= gross` on every invoice.
- `ResumeConservation`: resumed `outstanding = gross - paid` and within bounds.
- `ResumeOracleAgreement`: resumed paid, outstanding and unapplied equal the independent
  oracle.
- `FailedResumeNoState`: a refused resume emits no settlement state.
- `TypeOk`: finite state domains.

## Results

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_recon_journal.cfg` | no error | 21001 / 21000 |
| `weregild_recon_journal-mutant-tampered-paid-accepted.cfg` | `Inv` violated (expected) | 5 / 5 |
| `weregild_recon_journal-mutant-duplicate-row-accepted.cfg` | `Inv` violated (expected) | 3751 / 3751 |
| `weregild_recon_journal-mutant-count-mismatch-accepted.cfg` | `Inv` violated (expected) | 2251 / 2251 |
| `weregild_recon_journal-mutant-outstanding-mismatch-accepted.cfg` | `Inv` violated (expected) | 1501 / 1501 |
| `weregild_recon_journal-mutant-duplicate-prior-accepted.cfg` | `Inv` violated (expected) | 16051 / 16051 |
| `weregild_recon_journal-mutant-resume-overwrites-paid.cfg` | `Inv` violated (expected) | 302 / 302 |
| `weregild_recon_journal-mutant-roundtrip-mismatch.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_recon_journal-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 301 / 301 |

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of
  `reconcile.resume`, `reconcile.settle_core`, `store.save_reconciliation` and
  `store.load_reconciliation`; the real file format, escaping, size caps and Blood code
  remain covered by `weregild.store/store_recon_tests.blood` and
  `proof/wer35_recon_journal.json`.
- **Two invoices and a finite grid.** Two fixed invoices with bounded gross and a finite
  grid of paid, unapplied, payment, tamper and prior values; it is a bounded model check,
  not an unbounded proof over arbitrary journals.
- **The real store.** Atomic write, escaping, field caps and the lock file are covered by
  the store tests and the `WER-39` model, not this model.
- **`sTLA+` itself** is a compared translation of Java TLC, not a verified checker.
