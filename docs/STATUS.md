# weregild — status

Toolchain Blood 0.0.30. Proof-first: the library is defined by `inv.toml` (41 invariants),
`SPEC.md` (frozen semantics), `weregild.model` (slow integer reference model), `PROOF_HOLES.md`
(dependency assumptions), `docs/TRAP_AUDIT.md` (275 audited trap sites, 0 unreviewed),
`docs/LEMMAS.md` (paper proofs), `proof/` (artifacts with sha256 hashes), `proof/INV_MAP.md`
(945 tests mapped), `docs/LIMITS.md` (honest limits).

## CI (GitHub Actions)

GitHub Actions is billing-blocked on this private repository: runs are created and the jobs
fail without executing any step (0 steps, no log). The local gate below is the record of
truth; `ci.yml` stays in place for when Actions billing is restored (last checked
2026-12-29, run 52416647037: `SMT proofs and coag campaign` failed with 0 steps, gate job
cancelled).

## Gates

| Gate | Meaning | State |
|---|---|---|
| G0 | spec + no-float + every public API has an invariant | pass |
| G1 | comptime VAT rules (WER-11) | pass |
| G2 | invoice lifecycle, idempotency, conservation (WER-01/02/04/19/22) | pass |
| G3 | subscription proration, cycle geometry (WER-12/24) | pass |
| G4 | usage ingestion, tier rating (WER-13/23) | pass |
| G5 | FX + glotte locale formats (WER-14/21) | pass |
| G6 | PDF write path (WER-16) | pass |
| G7 | hash-chained audit + anchor (WER-05/28) | pass |
| G8 | aorte CLI + wire + store (WER-15/26) | pass |
| G-INV | INV-id gate: 945 tests scanned, 0 missing | pass |
| G-API | API coverage: 228/228 public functions mapped | pass |
| G-TRAP | trap-audit gate: 295 sites, 295 allowlisted, 0 unreviewed, 0 stale | pass |
| G-DOCS | doc-counts gate: every quoted count matches the tree | pass |
| G-SMT | z3 SMT suite: 41 files, 275 checks, all unsat | pass |
| G-TLA | TLA+ InvoiceBook idempotency model (4 configs, main + 3 mutants; `docs/TLA_MODEL.md`) | pass |
| G-TLA-CREDIT | TLA+ credit-ledger model: gross bound, journal conservation, replay, key uniqueness (4 configs; `docs/TLA_CREDIT_LEDGER.md`) | pass |
| G-TLA-SETTLE | TLA+ settlement model: balance bounds over a reference-first cascade and refunds against a structurally independent oracle, with oracle independence and load-bearing self-tests (6 configs; `docs/TLA_SETTLEMENT.md`) | pass |
| G-TLA-BILLING | TLA+ billing run model: conservation, replay identity, failed-run no-record and distinct invoice keys (6 configs; `docs/TLA_BILLING_RUN.md`) | pass |
| G-TLA-REFUND | TLA+ refund ledger model: conservation, paid monotonicity, refund bound, record append-only and failed-refund no-mutation (5 configs; `docs/TLA_REFUND.md`) | pass |
| G-TLA-LIFECYCLE | TLA+ invoice lifecycle and numbering model (6 configs; `docs/TLA_LIFECYCLE.md`) | pass |
| G-TLA-INVOICE-NUMBER | TLA+ invoice-book numbering model: per-book sequential gap-free zero-padded issuance, concurrent issuance, persistence, width/overflow bounds and an independent numbering oracle (9 configs; `docs/TLA_INVOICE_NUMBER.md`) | pass |
| G-TLA-USAGE | TLA+ usage idempotency model: duplicate and conflicting events, window totals (6 configs; `docs/TLA_USAGE_IDEMPOTENCY.md`) | pass |
| G-TLA-AUDIT | TLA+ audit chain model: append-only hash chain, tamper detection against a structurally independent oracle, with oracle independence and load-bearing self-tests (9 configs; `docs/TLA_AUDIT_CHAIN.md`) | pass |
| G-TLA-ALLOC | TLA+ allocation model: largest-remainder allocation conservation, floor/ceil bounds, non-negativity and independent oracle agreement with oracle independence and load-bearing self-tests (10 configs; `docs/TLA_ALLOCATION.md`) | pass |
| G-TLA-VAT | TLA+ VAT table model: EU-27 codes and rate ranges, net/tax/gross and treatment tags against a structurally independent oracle, with oracle independence and load-bearing self-tests (12 configs; `docs/TLA_VAT.md`) | pass |
| G-TLA-PRORATION | TLA+ proration bounds model: bounds, full-period identity, DivByZero, monotonicity and a structurally independent exact oracle across all 7 rounding modes, with oracle independence and load-bearing self-tests (9 configs; `docs/TLA_PRORATION.md`) | pass |
| G-TLA-STORE-LOCK | TLA+ store single-writer lock model: one holder, failed-acquire no-mutation, idempotent release and accurate reporting against an independent oracle (7 configs; `docs/TLA_STORE_LOCK.md`) | pass |
| G-TLA-AGEING | TLA+ ageing buckets model: bucket partition, totals and boundaries (7 configs; `docs/TLA_AGEING.md`) | pass |
| G-TLA-CYCLE | TLA+ cycle geometry and subscription status model: exact days/overlap/contains, saturation, allowed transitions against a structurally independent oracle, with oracle independence and load-bearing self-tests (9 configs; `docs/TLA_CYCLE.md`) | pass |
| G-TLA-FEE | TLA+ payment-processor fee model: net bounds, rate/net rejection, single rounding, zero-rate identity with settle and settlement bounds against an independent oracle (8 configs; `docs/TLA_FEE.md`) | pass |
| G-TLA-FX | TLA+ FX conversion model: single rounding into the target minor unit, half-minor-unit error bound, exact from==to identity across currencies, absent currency fails `std.Malformed` and agreement against an independent exact rational oracle (7 configs; `docs/TLA_FX.md`) | pass |
| G-TLA-FX-SETTLE | TLA+ cross-currency settlement model: single-rounding conversion and settlement bounds against an independent oracle (8 configs; `docs/TLA_FX_SETTLE.md`) | pass |
| G-TLA-RECON-JOURNAL | TLA+ reconciliation journal model: resume, prior validation and journal invariants (9 configs; `docs/TLA_RECON_JOURNAL.md`) | pass |
| G-TLA-RECONCILIATION-MATCH | TLA+ reconciliation matching model: payment to invoice matching, uniqueness and unapplied money (7 configs; `docs/TLA_RECONCILE_MATCH.md`) | pass |
| G-TLA-CREDIT-CONSERVATION | TLA+ credit conservation model: credited bounds and journal invariants (7 configs; `docs/TLA_CREDIT_CONSERVATION.md`) | pass |
| G-TLA-STORE-ATOMIC | TLA+ store atomic save model: write-then-rename atomicity and crash points (7 configs; `docs/TLA_STORE_ATOMIC.md`) | pass |
| G-TLA-MONEY-SCALE | TLA+ Money minor-unit scale model: stored scale equals currency minor units, exact parse/format/arithmetic and mismatch rejection against an independent oracle (7 configs; `docs/TLA_MONEY_SCALE.md`) | pass |
| G-TLA-CURRENCY-SEPARATION | TLA+ currency separation model: typed Money<C> handles refuse cross-currency add/sub/mul/div/compare, keep the operand currency and smuggle no conversion against an independent currency-type oracle (7 configs; `docs/TLA_CURRENCY_SEPARATION.md`) | pass |
| G-TLA-MONEY-PARSE | TLA+ Money parse model: total no trap, declared errors, no silent rounding, exponent bounds, parse-format-parse identity and independent parse/format oracle (7 configs; `docs/TLA_MONEY_PARSE.md`) | pass |
| G-TLA-MONEY-LAWS | TLA+ Money addition laws model: commutativity, associativity, zero identity, overflow and currency-mismatch refusal against an independent exact-addition oracle (8 configs; `docs/TLA_MONEY_LAWS.md`) | pass |
| G-TLA-WIRE-ROUNDTRIP | TLA+ wire round-trip model: encode/decode identity and refusal set (7 configs; `docs/TLA_WIRE.md`) | pass |
| G-TLA-LOCALE-PARSE | TLA+ locale parsing model: digit and separator normalisation, code stripping and independent oracle (8 configs; `docs/TLA_LOCALE_PARSE.md`) | pass |
| G-TLA-MONEY-FORMAT | TLA+ locale money formatting model: grouping, separators, fraction digits and fallback against an independent oracle (7 configs; `docs/TLA_MONEY_FORMAT.md`) | pass |
| G-TLA-CYCLE | TLA+ cycle geometry model: half-open subscription cycles, boundaries and geometry invariants against a structurally independent oracle, with oracle independence and load-bearing self-tests (9 configs; `docs/TLA_CYCLE.md`) | pass |
| G-TLA-USAGE-TIERS | TLA+ usage aggregation and tier rating model: half-open window sums, graduated slice pricing, volume reached-tier pricing and boundary mutants against a structurally independent oracle with oracle independence and load-bearing self-tests (9 configs; `docs/TLA_USAGE_TIERS.md`) | pass |
| G-TLA-OVERFLOW | TLA+ arithmetic overflow model: checked-add bounds and boundary behaviour (7 configs; `docs/TLA_OVERFLOW.md`) | pass |
| G-TLA-PDF | TLA+ PDF well-formedness model: %PDF-1.7 header, %%EOF, byte-accurate xref offsets and pointers, /Count, /Kids, /Contents refs, /Length, exact subtotal/tax/total lines, determinism and independently re-derived validator oracles (15 configs; `docs/TLA_PDF.md`) | pass |
| G-TLA-SINGLE-ROUNDING | TLA+ single-rounding money model: one direct rounding into minor units, exact ties, exact parse without silent rounding, output scale equals currency and output determinism against an independent oracle (7 configs; `docs/TLA_SINGLE_ROUNDING.md`) | pass |
| G-TLA-CREDIT-NUMBER | TLA+ credit numbering and idempotency model: gap-free numbering, key replay and journal conservation (7 configs; `docs/TLA_CREDIT_NUMBER.md`) | pass |
| G-TLA-EINVOICE | TLA+ e-invoice XML model: UBL element structure, escaping and amount agreement against an independent validator oracle, with oracle independence and load-bearing self-tests (17 configs; `docs/TLA_EINVOICE.md`) | pass |
| G-TLA-TOTALS | TLA+ invoice totals conservation model: subtotal = sum(line net), tax = sum(line tax), total = sum(line gross) = subtotal + tax exactly in minor units, single per-line rounding and no drift loss against an independent oracle (8 configs; `docs/TLA_TOTALS.md`) | pass |
| G-TLA-TOTALITY | TLA+ totality model: no public API traps on bad input, every failure is a declared error, no unchecked indexing or division by zero on a reachable path, against an independent oracle (12 configs; `docs/TLA_TOTALITY.md`) | pass |
| G-TLA-ANCHOR | TLA+ external audit anchor model: verify iff root+size+keyed mac match, rollback/extension/rewrite/wrong-key rejected against an independent oracle (9 configs; `docs/TLA_ANCHOR.md`) | pass |
| G-TLA-INV-SCANNER | TLA+ INV-id scanner model: title/preceding/body id counting, dedup and near-miss rejection against an independent ordered line-level oracle, with oracle independence and load-bearing self-tests (11 configs; `docs/TLA_INV_SCANNER.md`) | pass |
| G-TLA-NO-FLOAT | TLA+ no-float scanner model: forbidden token occurrence counting and order, comment/string/raw-string skipping, near-miss rejection and exact identifier decision against an independent fixture oracle (11 configs; `docs/TLA_NO_FLOAT.md`) | pass |
| G-TLA-ALLOC-FREE | TLA+ allocation-free hot-path model: money add/sub/mul/div/compare and tax_on report zero heap allocations, exact half-even rounded values, overflow and DivByZero refusal and an independent hot-path oracle (11 configs; `docs/TLA_ALLOC_FREE.md`) | pass |

## Test totals

`blood test`: 945 passed, 0 failed. `blood lint`: 0 findings. `blood check`: ok (10 members).
`blood run weregild.gates.main -- weregild`: G0 no-float OK (74 files).

## Proof-first registry (inv.toml)

41 invariants — tiers: T0: 6, T2: 1, T3: 33, T4: 1; statuses: enforced: 6, modeled: 1, proven: 33, stated: 1; 31 artifact hashes stamped.

| INV | Tier | Target | Status | Artifact |
|---|---|---|---|---|
| WER-01 | T3 | T3 | proven | `proof/wer01_conservation.json` |
| WER-02 | T3 | T0 | proven | `proof/wer02_idempotency.json` |
| WER-03 | T0 | T0 | enforced | — |
| WER-04 | T3 | T0 | proven | `proof/wer04_lifecycle.json` |
| WER-05 | T3 | T3 | proven | `proof/wer05_audit_chain.json` |
| WER-06 | T3 | T3 | proven | `proof/wer06_rounding.json` |
| WER-07 | T3 | T3 | proven | `proof/wer07_allocate.json` |
| WER-08 | T3 | T0 | proven | `proof/wer08_parse.json` |
| WER-09 | T0 | T0 | enforced | — |
| WER-10 | T0 | T0 | enforced | — |
| WER-11 | T3 | T1 | proven | `proof/wer11_vat.json` |
| WER-12 | T3 | T3 | proven | `proof/wer12_proration.json` |
| WER-13 | T3 | T0 | proven | `proof/wer13_usage.json` |
| WER-14 | T3 | T1 | proven | `proof/wer14_fx.json` |
| WER-15 | T3 | T1 | proven | `proof/wer15_wire.json` |
| WER-16 | T3 | T2 | proven | `proof/wer16_pdf.json` |
| WER-17 | T2 | T0 | modeled | `proof/wer17_trap_audit.json` |
| WER-18 | T0 | T0 | enforced | — |
| WER-19 | T3 | T1 | proven | `proof/wer19_billing.json` |
| WER-20 | T0 | T0 | enforced | — |
| WER-21 | T4 | T2 | stated | — |
| WER-22 | T3 | T1 | proven | — |
| WER-23 | T3 | T2 | proven | `proof/wer23_usage_pricing.json` |
| WER-24 | T3 | T2 | proven | `proof/wer24_cycle.json` |
| WER-25 | T0 | T0 | enforced | — |
| WER-26 | T3 | T2 | proven | `proof/wer26_store_atomic.json` |
| WER-27 | T3 | T1 | proven | `proof/wer27_add_algebra.json` |
| WER-28 | T3 | T3 | proven | `proof/wer28_anchor.json` |
| WER-29 | T3 | T3 | proven | — (SMT `proof/smt/wer29_credit_bound.smt2`) |
| WER-30 | T3 | T1 | proven | — (SMT `proof/smt/wer30_credit_numbering.smt2`) |
| WER-31 | T3 | T2 | proven | `proof/wer31_einvoice.json` |
| WER-32 | T3 | T2 | proven | `proof/wer32_locale_parse.json` |
| WER-33 | T3 | T2 | proven | `proof/wer33_reconcile.json` |
| WER-34 | T3 | T2 | proven | `proof/wer34_settlement.json` |
| WER-35 | T3 | T2 | proven | `proof/wer35_recon_journal.json` |
| WER-36 | T3 | T2 | proven | `proof/wer36_refund.json` |
| WER-37 | T3 | T2 | proven | `proof/wer37_fx_settle.json` |
| WER-38 | T3 | T2 | proven | `proof/wer38_fees.json` |
| WER-39 | T3 | T2 | proven | `proof/wer39_store_lock.json` |
| WER-40 | T3 | T2 | proven | `proof/wer40_aging.json` |
| WER-41 | T3 | T2 | proven | `proof/wer41_ubl_import.json` (+ `proof/smt/wer41_ubl_import.smt2`) |

## Phase log


| Phase | Scope | Doc | State |
|---|---|---|---|
| R0 | `Money<Cur>` decimal, G0 | [R0.md](R0.md) | done |
| R1 | comptime VAT rules, G1 | [phases/R1.md](phases/R1.md) | done |
| R2 | invoice lifecycle, G2 | [phases/R2.md](phases/R2.md) | done |
| R3 | subscription proration, G3 | [phases/R3.md](phases/R3.md) | done |
| R4 | usage ingestion, G4 | [phases/R4.md](phases/R4.md) | done |
| R5 | fx + glotte locale formats, G5 | [phases/R5.md](phases/R5.md) | done |
| R6 | PDF write + audit + aorte CLI, G6–G8 | [phases/R6.md](phases/R6.md) | done |
| W2 | hardening: edge/fuzz, benchmarks, API/SECURITY/ERRORS/FUZZING docs | — | done |
| W3 | wire, billing orchestrator, PDF layout, store | — | done |
| W4 | proof-first: SPEC, inv.toml, model, T2 artifacts, T1 contracts | — | done |
| W5 | trap fixes, coag campaign, lemmas, INV-id gate | — | done |
| W6 | INV gate cleared (0 missing), WER-23/24/26/27 discharges | — | done |
| W7 | bench checksum closed + hot-path budgets, linear OneShotKey + typed invoice, VAT table ensures, adversarial tests, 6 coag targets, docs/GOLDENS | — | done |
| W8 | billing replay identity fix, glotte v0.4.0 15-locale goldens, wire/typed T1 contracts, deeper coag campaign (12,288 execs), tier audit | — | done |
| W9 | z3 SMT proofs (4 INV to T3), API-coverage gate 148/148, financial edge tests, PDF/wire scaling budgets | — | done |
| W10 | z3 proofs for conservation/lifecycle/idempotency/audit/usage/store/fx/tiers/wire/numbering (11 more INV -> T3), 1000-line + 96-bit boundary tests, new @budget paths, W10 budgets | — | done |
| W11 | z3 proofs for parse/PDF xref/cycle geometry/billing (4 more INV -> T3), tier audit refresh, docs sync | — | done |
| W12 | trap-audit gate, CLI adversarial script (33 cases, 2 CLI fixes), PDF/invoice membership tests, RELEASE/CHANGELOG/RELEASE_EVIDENCE docs | — | done |
| W21 | WER-28 anchor invariant + z3 proof (T2->T3), anchor benchmarks + W21 baseline (44 rows), docs sync (31 invariants) | — | done |
| W20 | audit head anchor (keyed digest, rollback/rewrite detection) + store anchor, book/journal adversarial tests, 3-pass bench stability | — | done |
| W19 | coag soak (2 seeds × 16,384/target, 294,912 execs 0 failures), multi-currency billing/book tests (USD/JPY/KWD), full CI dry run exit 0 | — | done |
| W18 | InvoiceBook persistence (wire encode_book/decode_book, store save_book/load_book), second audit + CLI same-currency fix + store save bounds, W18 persistence budgets | — | done |
| W17 | CLAIMS.md index + docs/LIMITS.md, security review (PDF injection, idempotency replay, store tamper/rollback), coag round 3 wire-decode target (36,864 execs), decimal-extreme tests | — | done |
| W16 | bug fixes from fresh-eyes audit: cross-period billing journal preserved (rebind), IntraEuB2C destination VAT rate | — | done |
| W15 | CI workflow + tools/ci.sh release gate script, examples member (quickstart, usage_to_invoice), independent correctness audit, 23 new tests | — | done |
| W14 | oracle extension (usage/cycles/invoices, 52,116 entries), profile/alloc report + 9 new zero-alloc budgets, release docs consistency sweep | — | done |
| W13 | security review fixes (store u64-overflow trap, wire 4 MiB decode cap, store size bounds, CLI argv sanitisation + atomic --out), coag round 2 (8 targets, 32,768 execs), Python-decimal differential oracle (52,116 goldens) | — | done |

## Finish gate (run from the repo root)

```sh
export PATH="$HOME/.blood/bin:$PATH"
bash tools/ci.sh --db /tmp/wg-ci-db --with-bench --with-cli
```

Last full run (2027-01-01, wave 94, Blood 0.0.30, `--with-cli`, bench compare skipped):
`PASS: weregild release gate (53 steps)` — check, lint, 945 tests, G0 no-float (74 files),
INV-id, API coverage 228/228, trap audit 295/295, doc counts, SMT 41/275, the forty-one TLA+
gates (idempotency, credit ledger, settlement, billing run, refund, lifecycle, usage
idempotency, audit chain, allocation, VAT table, proration, store lock, ageing, fee
settlement, cross-currency settlement, reconciliation journal, reconciliation matching,
invoice numbering, credit conservation, cycle geometry) and 198
adversarial CLI cases all green in one uninterrupted run.
