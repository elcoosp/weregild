# TLA+ model — billing run conservation and replay

`WER-19` covers the billing run orchestrator: `run()` totals equal the sum of line
nets/taxes, a replayed key returns the identical invoice and totals without mutating the
book, a failed run records nothing, and distinct keys issue distinct invoices. This model
gives the orchestrator and its key journal an explicit finite state-machine check.

`specs/weregild_billing_run.tla` models `weregild.billing/billing.blood`'s `run` on top of
`weregild/invoice.blood`'s `InvoiceBook.apply` journal:

- `Run(k, r)` probes the value-keyed journal: a key already recorded returns the recorded
  invoice with its recorded totals (`Replayed`) and mutates neither the journal nor the
  number sequence;
- a fresh key with a non-empty request drafts the invoice from fixed line nets/taxes,
  applies `Issue` under the key, appends exactly one journal entry and advances the
  invoice-number sequence by one, returning totals equal to the sum of line nets/taxes;
- an empty request is refused (`EmptyInvoice`) and records nothing.

The finite abstraction has two idempotency keys, three non-empty requests (line nets/taxes
fixed: `r1` = 2/1, `r2` = 4/0 + 3/1, `r3` = 1/1), one empty request, at most three journal
entries and a sequence bound of 3.

| File | Role |
| --- | --- |
| `specs/weregild_billing_run.tla` | model: journal, sequence, `Run`, the WER-19 invariants |
| `specs/weregild_billing_run.cfg` | main config: replay lookup, totals, failure and key persistence enabled |
| `specs/weregild_billing_run-mutant-replay.cfg` | mutant: a repeated key reissues and records a duplicate-key invoice — must fail |
| `specs/weregild_billing_run-mutant-overwrite.cfg` | mutant: a repeated key overwrites its recorded invoice in place — must fail |
| `specs/weregild_billing_run-mutant-totals.cfg` | mutant: run totals omit line tax — must fail |
| `specs/weregild_billing_run-mutant-partial.cfg` | mutant: a refused empty request partially commits a journal entry — must fail |
| `specs/weregild_billing_run-mutant-nokey.cfg` | mutant: a fresh application does not persist its key — must fail |
| `tools/tla_billing_run.sh` | gate: runs all six configs, checks expected verdicts, docs, proof JSON and the WER-19 mechanism note |
| `proof/tla_billing_run.json` | gate record |

## Run

```sh
./tools/tla_billing_run.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work, requires `INVARIANT Inv` in every config, and requires
`docs/TLA_BILLING_RUN.md`, `proof/tla_billing_run.json` and the `inv.toml` WER-19 mechanism
note citing the model and the gate.

## Invariants checked (main config)

- `Conservation`: run totals equal the sum of line nets/taxes and `total = subtotal + tax`.
- `ReplayIdentical`: a replay returns the invoice recorded before the call with its recorded
  totals.
- `ReplayNoMutation`: a replay leaves the journal and the number sequence unchanged.
- `FailedNoMutation`: an empty request records nothing and mints no number.
- `AppliedRecords`: a fresh key appends exactly one entry and advances the sequence by one.
- `JournalUnique`: no key appears twice in the journal.
- `DistinctResponses`: distinct keys map to distinct invoice numbers.
- `TypeOk`: journal length and sequence stay inside their bounds.

## Results (2026-12-31, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_billing_run.cfg` | no error | 601 / 75 |
| `weregild_billing_run-mutant-replay.cfg` | `Inv` violated (expected) | 10 / 10 |
| `weregild_billing_run-mutant-overwrite.cfg` | `Inv` violated (expected) | 10 / 10 |
| `weregild_billing_run-mutant-totals.cfg` | `Inv` violated (expected) | 2 / 2 |
| `weregild_billing_run-mutant-partial.cfg` | `Inv` violated (expected) | 8 / 8 |
| `weregild_billing_run-mutant-nokey.cfg` | `Inv` violated (expected) | 2 / 2 |

Each mutant trips its intended property: replay trips `JournalUnique`, `ReplayIdentical`
and `ReplayNoMutation`; overwrite trips `ReplayIdentical` and `ReplayNoMutation`; totals
trips `Conservation`; partial trips `FailedNoMutation`; nokey trips `AppliedRecords`.

No new implementation defect was found; the model confirms WER-19 and pins five plausible
regressions of the orchestrator and journal.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of `run`,
  `InvoiceBook.apply` and `Invoice.totals`; decimal rounding, PDF rendering, audit-log
  digests and the exhaustive test domain stay with the WER-19 tests and the SMT obligation.
- **Fixed line arithmetic.** Requests carry fixed net/tax lines rather than symbolic money;
  VAT-rate normalisation per treatment is modelled in the WER-11/WER-13 proofs and tests.
- **Small domain.** Two keys, four requests, three journal entries and a sequence bound of
  3; this is a bounded exhaustive check, not a proof for arbitrary books.
- **Sequential host.** One serialized host, matching `docs/LIMITS.md`'s no-concurrency
  contract; concurrent writers are outside the model.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
