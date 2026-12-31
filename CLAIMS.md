# weregild — claims index

`inv.toml` is the **source of truth** for what weregild promises. This file is a
human-readable index of that registry and its evidence; if the two ever disagree, the
registry and the tree win. Nothing here is claimed unless an artifact, gate or test in the
repository supports it.

Tier ladder: T0 construction / compiler theorem, T1 contracts, T2 bounded exhaustive /
FSM model-check, T3 kernel proof / algebraic lemma (machine-checked SMT or differential over
the reference model), T4 justified residue. Every claim carries a gate (`G0`..`G8`) from the
registry; `G0` is the standing gate (no binary float + totals + API invariants) and the
phase gates map as noted in `inv.toml`.

## Invariants (31, `inv.toml`)

| ID | Statement | Tier | Status | Artifact |
|---|---|---|---|---|
| WER-01 | Conservation: invoice subtotal = sum(line net), tax = sum(line tax), total = sum(line gross) = subtotal + tax, exactly in minor units. | T3 | proven | `proof/wer01_conservation.json` |
| WER-02 | Idempotency: applying a command under an already-recorded IdempotencyKey returns the recorded invoice and mutates no state, numbering or journal; a failed command records nothing. | T3 | proven | `proof/wer02_idempotency.json` |
| WER-03 | Currency separation: `Money<A>` and `Money<B>` cannot be combined unless A = B; no arithmetic crosses currencies. | T0 | enforced | — (compile-time type parameter) |
| WER-04 | Invoice lifecycle stays within the allowed transition relation; Paid and Void are absorbing (terminal). | T3 | proven | `proof/wer04_lifecycle.json` |
| WER-05 | Audit trail: every mutation is chained (entry hash commits seq + previous hash + payload hash) and append-only; altering, reordering or dropping an entry breaks `verify()`. | T3 | proven | `proof/wer05_audit_chain.json` |
| WER-06 | Single rounding: every money operation rounds once directly into the currency's minor unit with the declared Rounding mode; ties and half-cases are exact; parse is exact (no silent rounding). | T3 | proven | `proof/wer06_rounding.json` |
| WER-07 | Allocation conservation: the shares of `allocate(amount, weights)` always sum exactly to amount. | T3 | proven | `proof/wer07_allocate.json` |
| WER-08 | `Money.parse` is total and exact: every input either fails a declared error or yields a Money whose format re-parses to the same value. | T3 | proven | `proof/wer08_parse.json` |
| WER-09 | No wrap or saturation: every arithmetic overflow on Money fails `std.Overflow`. | T0 | enforced | — (checked `pkg/decimal` ops) |
| WER-10 | No binary floating point appears in library source (`f32`, `f64`, `to_f64`, `from_f64`, `to_f32`, `from_f32`). | T0 | enforced | — (`weregild.gates` G0 scan) |
| WER-11 | VAT table validity: EU-27 rows have unique codes and in-range basis points; for every row `tax_on(net)` yields gross = net + tax; reverse charge/export/exempt yield zero tax with the treatment tag. | T3 | proven | `proof/wer11_vat.json` |
| WER-12 | Proration bounds: for amount >= 0 and 0 <= kept <= total, `0 <= prorate(...) <= amount`; `prorate(amount, total, total) = amount`; `total = 0` fails `std.DivByZero`. | T3 | proven | `proof/wer12_proration.json` |
| WER-13 | Usage idempotency: ingesting the same event twice counts it once; a same-id different-payload event is Conflict and changes nothing. | T3 | proven | `proof/wer13_usage.json` |
| WER-14 | FX single rounding: conversions round once into the target minor unit; EUR -> EUR is the identity exactly; an absent currency fails `std.Malformed`. | T3 | proven | `proof/wer14_fx.json` |
| WER-15 | Wire round-trip: `decode(encode(x)) = x` exactly for money, line items, totals, invoices, usage events and audit entries; mismatched currency and sub-minor digits fail. | T3 | proven | `proof/wer15_wire.json` |
| WER-16 | PDF well-formedness: every emitted document starts with `%PDF-1.7`, ends with `%%EOF`, carries a byte-accurate xref, validates through `pkg/pdf` with the expected page count, and is deterministic for identical inputs. | T3 | proven | `proof/wer16_pdf.json` |
| WER-17 | Totality: no public API traps on bad input; every failure is a declared error; no unchecked indexing or division by zero on a reachable path. | T2 | modeled | `proof/wer17_trap_audit.json` |
| WER-18 | Money invariant: every stored Money amount carries scale == currency minor units; currencies with 0, 2 and 3 minor units behave accordingly. | T0 | enforced | — (private field + constructors) |
| WER-19 | Billing run conservation and replay: `run()` totals equal the sum of line nets/taxes, and a replayed key returns the identical invoice, totals and PDF bytes. | T3 | proven | `proof/wer19_billing.json` |
| WER-20 | Allocation-free hot path: money add/sub/mul/div/compare and `tax_on` perform zero heap allocations. | T0 | enforced | — (`@budget` tests) |
| WER-21 | Locale money formatting delegates to glotte with the currency's exact minor-unit digits and falls back to `Money.format` for an unparseable locale tag. | T4 | stated | — (`proof/wer21_format.json` extra; justified T4) |
| WER-22 | Invoice numbering is sequential, gap-free and zero-padded: `PREFIX-000001`, `PREFIX-000002`, ... per InvoiceBook. | T3 | proven | — (`proof/smt/wer22_numbering.smt2`) |
| WER-23 | Usage aggregation and tier rating: `total_between` sums exact decimals over half-open `[from, to)`; graduated tiers price each slice at its own unit price and volume mode prices whole quantity at the reached tier. | T3 | proven | `proof/wer23_usage_pricing.json` |
| WER-24 | Cycle geometry and subscription status: days/overlap/contains are exact on valid cycles, saturate on extreme direct literals, and trial -> active -> canceled transitions stay within the allowed relation. | T3 | proven | `proof/wer24_cycle.json` |
| WER-25 | Gate self-consistency: the INV-id gate counts test titles, preceding comments and body comments correctly and never accepts near-miss tokens. | T0 | enforced | — (`weregild.gates/invmap_tests.blood`) |
| WER-26 | Store atomic replacement: a save leaves either the old or the new file, never a torn file, and no temp file survives a successful save. | T3 | proven | `proof/wer26_store_atomic.json` |
| WER-27 | Money addition is commutative and associative on the bounded domain (`a+b = b+a`, `(a+b)+c = a+(b+c)`). | T3 | proven | `proof/wer27_add_algebra.json` |
| WER-28 | Audit anchor soundness: an `Anchor` (head, size, keyed mac) verifies a log only if the log's Merkle root and length equal the anchored ones and the keyed digest matches, so rollback, extension and rewrite of the log fail verification. | T3 | proven | `proof/wer28_anchor.json` |
| WER-29 | Credit conservation and over-credit bound: credit-note totals equal the invoice line arithmetic, and the cumulative gross credited against one invoice never exceeds its gross; an over-credit fails `OverCredit` and records nothing. | T3 | proven | — (SMT proof `proof/smt/wer29_credit_bound.smt2`) |
| WER-30 | Credit numbering and idempotency: `CreditLedger.next_number` issues sequential gap-free zero-padded numbers; a recorded key replays the recorded note, and a refused credit records nothing. | T3 | proven | — (SMT proof `proof/smt/wer30_credit_numbering.smt2`) |
| WER-31 | E-invoice XML: `to_ubl` emits a deterministic UBL 2.1 / EN 16931 invoice with exact amounts, every text field XML-escaped, and refuses empty invoices, empty fields and malformed dates. | T3 | proven | `proof/wer31_einvoice.json` |
| WER-39 | Store single-writer lock: `store.acquire_lock` creates `<document>.lock` with an exclusive create (a second acquire fails `std.Malformed`), `release_lock` removes it idempotently and `lock_is_held` reports it. | T3 | proven | `proof/wer39_store_lock.json` |
| WER-38 | Payment-processor fees at settlement: `reconcile.settle_with_fee` deducts one rounded fee of `fee_bps` basis points from each payment and settles only the net; a rate above 10000 bps and a net that is not positive are refused. | T3 | proven | `proof/wer38_fees.json` |
| WER-37 | Cross-currency settlement: `reconcile.settle_converted` converts each payment through the EUR cross with a single rounding into the invoice currency and then applies the settlement rules; a payment that converts to zero and an unknown currency are refused. | T3 | proven | `proof/wer37_fx_settle.json` |
| WER-36 | Settlement refunds: `reconcile.refund` lowers one settlement's paid amount and re-opens its outstanding balance, refusing an unknown invoice, a non-positive refund or a refund above what was paid. | T3 | proven | `proof/wer36_refund.json` |
| WER-35 | Reconciliation journal persistence and resume: a saved `Reconciliation` reloads exactly through the `@recon` store section and `reconcile.resume` carries prior paid amounts into new payments, refusing tampered or stale journals. | T3 | proven | `proof/wer35_recon_journal.json` |
| WER-34 | Partial payments and cascade settlement: `reconcile.settle` applies each payment to the invoice its reference names then cascades the remainder in input order; balances never go negative, non-Issued invoices are never settled, leftover money is unapplied. | T3 | proven | `proof/wer34_settlement.json` |
| WER-33 | Bank-statement ingest and reconciliation: `parse_payments` reads `date,amount,reference` rows under a locale and refuses a malformed row, a non-calendar date or a non-positive amount; `reconcile` settles each Issued invoice at most once, reference-first then unique amount. | T3 | proven | `proof/wer33_reconcile.json` |
| WER-32 | Locale-aware amount parsing: `format.parse_money` honours the locale's decimal separator and validates grouping, returning the exact `Money` value; malformed text fails `std.Malformed` and digits beyond the minor unit fail `decimal.Inexact`. | T3 | proven | `proof/wer32_locale_parse.json` |

Registry-wide totals (checked against `inv.toml`): 40 invariants — tiers T0 6, T2 1, T3 32,
T4 1; statuses enforced 6, modeled 1, proven 32, stated 1 (WER-21, the T4 justified
residue). 30 invariants carry a present SHA-256-stamped JSON artifact under `proof/`; the
rows without an artifact hash are the six T0 enforced invariants, the SMT-only WER-22
(`artifact = ""`) and the T4 residue WER-21. WER-01..WER-40 also
carry the
SMT files, contracts and phase-gate assignments listed in `inv.toml` under
`extra_artifacts`, `mechanism` and `gate`; read those from the registry.

## Gates

The finish gate (see `docs/STATUS.md`) runs the whole evidence set. Current state measured
on the wave-51 tree (2026-12-30, Blood 0.0.29):

| Gate | Command | Meaning | State |
|---|---|---|---|
| G0 | `blood run weregild.gates.main -- weregild` | No binary float in library source (token-level scan; 69 files) + spec/API invariants. | pass |
| INV-id | `blood run weregild.gates.main -- --inv-map <members>` | Every test cites an INV-id (828 tests scanned, 0 missing); map in `proof/INV_MAP.md`. | pass |
| API-coverage | `blood run weregild.gates.main -- --api-coverage weregild` | Every public function of package `weregild` maps to an INV-id (210/210 mapped, 210 entries, 0 uncovered, 0 stale; `proof/API_COVERAGE.md`). | pass |
| trap-audit | `blood run weregild.gates.main -- --trap-audit` | Every trap site in the library is allowlisted/reviewed (188 sites, 188 allowlisted, 0 unreviewed, 0 stale; `docs/TRAP_AUDIT.md`). | pass |
| SMT | `sh proof/smt/run.sh` | Every `(check-sat)` in `proof/smt/*.smt2` answers `unsat` under Z3 5.5.0 (37 files, 252 checks, 0 failed; `docs/SMT_PROOFS.md`). | pass |

The registry also assigns phase gates `G0`..`G8` to each invariant (e.g. G1 VAT, G2 invoice
lifecycle, G3 subscription, G4 usage, G5 FX/format, G6 PDF, G7 audit, G8 wire/store); those
are recorded per invariant in `inv.toml` and summarised in `docs/STATUS.md`.

## Artifact summary

| Evidence | Count | Where |
|---|---:|---|
| Invariants in the registry | 39 | `inv.toml` |
| Primary proof artifacts (SHA-256 stamped) | 30 present (the T0 enforced rows, WER-22 and WER-21 carry no artifact hash) | `proof/wer*.json` |
| Contract artifacts (additional, referenced by `extra_artifacts`) | 6 | `proof/wer*_contracts.json` |
| SMT-LIB2 proof files / obligations | 37 files / 252 checks, 0 failed | `proof/smt/*.smt2`, `docs/SMT_PROOFS.md` |
| External Python-decimal oracle entries | 52,116 entries, 0 failures | `fixtures/goldens.json`, `docs/ORACLE.md`, `proof/oracle_diff.json` |
| Coag campaign targets | 9 targets; latest run 147,456 executions (16,384 each, seed 20261229); two-seed soak 294,912 executions, 0 failures | `proof/coag_campaign.json`, `docs/FUZZING.md` |
| Trap sites audited | 188 sites in the library, 188 allowlisted, 0 unreviewed, 0 stale (gate); 132 sites classified in the audit, 0 open | `docs/TRAP_AUDIT.md`, `proof/trap_allowlist.txt` |
| Test declarations mapped to INV-ids | 828 tests, 0 missing | `proof/INV_MAP.md` |
| Public functions mapped to INV-ids | 210/210 | `proof/API_COVERAGE.md` |

Every claim above is backed by the named file or gate; a claim without a live artifact or
gate is not part of this index. Known gaps and assumptions are stated explicitly in
`PROOF_HOLES.md`, `docs/SECURITY.md` ("Residual risks and limitations") and
`docs/LIMITS.md`.
