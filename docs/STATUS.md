# weregild — status

Toolchain Blood 0.0.25. Proof-first: the library is defined by `inv.toml` (27 invariants),
`SPEC.md` (frozen semantics), `weregild.model` (slow integer reference model), `PROOF_HOLES.md`
(dependency assumptions), `docs/TRAP_AUDIT.md` (83 trap sites, 0 open), `docs/LEMMAS.md`
(paper proofs), `proof/` (artifacts with sha256 hashes), `proof/INV_MAP.md` (678 tests mapped).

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
| G7 | hash-chained audit (WER-05) | pass |
| G8 | aorte CLI + wire + store (WER-15/26) | pass |
| G-INV | INV-id gate: 678 tests scanned, 0 missing | pass |

## Test totals

`blood test`: 678 passed, 0 failed. `blood lint`: 0 findings. `blood check`: ok (9 members).
`blood run weregild.gates.main -- weregild`: G0 no-float OK (36 files).

## Proof-first registry (inv.toml)

27 invariants — tiers: T0: 6, T2: 1, T3: 19, T4: 1; statuses: enforced: 6, modeled: 1, proven: 19, stated: 1; 19 artifact hashes stamped.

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
|---|---|---|---|---|
| WER-01 | T3 | T3 | proven | `proof/wer01_conservation.json` |
| WER-02 | T3 | T0 | proven | `proof/wer02_idempotency.json` |
| WER-03 | T0 | T0 | enforced | — |
| WER-04 | T3 | T0 | proven | `proof/wer04_lifecycle.json` |
| WER-05 | T3 | T3 | proven | `proof/wer05_audit_chain.json` |
| WER-06 | T3 | T3 | proven | `proof/wer06_rounding.json` |
| WER-07 | T3 | T3 | proven | `proof/wer07_allocate.json` |
| WER-08 | T2 | T0 | modeled | `proof/wer08_parse.json` |
| WER-09 | T0 | T0 | enforced | — |
| WER-10 | T0 | T0 | enforced | — |
| WER-11 | T3 | T1 | proven | `proof/wer11_vat.json` |
| WER-12 | T3 | T3 | proven | `proof/wer12_proration.json` |
| WER-13 | T3 | T0 | proven | `proof/wer13_usage.json` |
| WER-14 | T3 | T1 | proven | `proof/wer14_fx.json` |
| WER-15 | T3 | T1 | proven | `proof/wer15_wire.json` |
| WER-16 | T2 | T2 | modeled | `proof/wer16_pdf.json` |
| WER-17 | T2 | T0 | modeled | `proof/wer17_trap_audit.json` |
| WER-18 | T0 | T0 | enforced | — |
| WER-19 | T2 | T1 | modeled | `proof/wer19_billing.json` |
| WER-20 | T0 | T0 | enforced | — |
| WER-21 | T4 | T2 | stated | — |
| WER-22 | T3 | T1 | proven | — |
| WER-23 | T3 | T2 | proven | `proof/wer23_usage_pricing.json` |
| WER-24 | T2 | T2 | stated | `proof/wer24_cycle.json` |
| WER-25 | T0 | T0 | enforced | — |
| WER-26 | T3 | T2 | proven | `proof/wer26_store_atomic.json` |
| WER-27 | T3 | T1 | proven | `proof/wer27_add_algebra.json` |
|---|---|---|---|---|
| WER-01 | T2 | T3 | modeled | `proof/wer01_conservation.json` |
| WER-02 | T2 | T0 | modeled | `proof/wer02_idempotency.json` |
| WER-03 | T0 | T0 | enforced | — |
| WER-04 | T2 | T0 | modeled | `proof/wer04_lifecycle.json` |
| WER-05 | T2 | T3 | modeled | `proof/wer05_audit_chain.json` |
| WER-06 | T3 | T3 | proven | `proof/wer06_rounding.json` |
| WER-07 | T3 | T3 | proven | `proof/wer07_allocate.json` |
| WER-08 | T2 | T0 | modeled | `proof/wer08_parse.json` |
| WER-09 | T0 | T0 | enforced | — |
| WER-10 | T0 | T0 | enforced | — |
| WER-11 | T3 | T1 | proven | `proof/wer11_vat.json` |
| WER-12 | T3 | T3 | proven | `proof/wer12_proration.json` |
| WER-13 | T2 | T0 | modeled | `proof/wer13_usage.json` |
| WER-14 | T2 | T1 | modeled | `proof/wer14_fx.json` |
| WER-15 | T2 | T1 | modeled | `proof/wer15_wire.json` |
| WER-16 | T2 | T2 | modeled | `proof/wer16_pdf.json` |
| WER-17 | T2 | T0 | modeled | `proof/wer17_trap_audit.json` |
| WER-18 | T0 | T0 | enforced | — |
| WER-19 | T2 | T1 | modeled | `proof/wer19_billing.json` |
| WER-20 | T0 | T0 | enforced | — |
| WER-21 | T4 | T2 | stated | — |
| WER-22 | T2 | T1 | stated | — |
| WER-23 | T2 | T2 | stated | `proof/wer23_usage_pricing.json` |
| WER-24 | T2 | T2 | stated | `proof/wer24_cycle.json` |
| WER-25 | T0 | T0 | enforced | — |
| WER-26 | T2 | T2 | stated | `proof/wer26_store_atomic.json` |
| WER-27 | T2 | T1 | stated | `proof/wer27_add_algebra.json` |
|---|---|---|---|---|
| WER-01 | T2 | T3 | modeled | `proof/wer01_conservation.json` |
| WER-02 | T2 | T0 | modeled | `proof/wer02_idempotency.json` |
| WER-03 | T0 | T0 | enforced | — |
| WER-04 | T2 | T0 | modeled | `proof/wer04_lifecycle.json` |
| WER-05 | T2 | T3 | modeled | `proof/wer05_audit_chain.json` |
| WER-06 | T2 | T3 | modeled | `proof/wer06_rounding.json` |
| WER-07 | T2 | T3 | modeled | `proof/wer07_allocate.json` |
| WER-08 | T2 | T0 | modeled | `proof/wer08_parse.json` |
| WER-09 | T0 | T0 | enforced | — |
| WER-10 | T0 | T0 | enforced | — |
| WER-11 | T2 | T1 | modeled | `proof/wer11_vat.json` |
| WER-12 | T2 | T3 | modeled | `proof/wer12_proration.json` |
| WER-13 | T2 | T0 | modeled | `proof/wer13_usage.json` |
| WER-14 | T2 | T1 | modeled | `proof/wer14_fx.json` |
| WER-15 | T2 | T1 | modeled | `proof/wer15_wire.json` |
| WER-16 | T2 | T2 | modeled | `proof/wer16_pdf.json` |
| WER-17 | T2 | T0 | modeled | `proof/wer17_trap_audit.json` |
| WER-18 | T0 | T0 | enforced | — |
| WER-19 | T2 | T1 | modeled | `proof/wer19_billing.json` |
| WER-20 | T0 | T0 | enforced | — |
| WER-21 | T4 | T2 | stated | — |
| WER-22 | T2 | T1 | stated | — |
| WER-23 | T2 | T2 | stated | `proof/wer23_usage_pricing.json` |
| WER-24 | T2 | T2 | stated | `proof/wer24_cycle.json` |
| WER-25 | T0 | T0 | enforced | — |
| WER-26 | T2 | T2 | stated | `proof/wer26_store_atomic.json` |
| WER-27 | T2 | T1 | stated | `proof/wer27_add_algebra.json` |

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
blood check && blood lint && blood test
blood run weregild.gates.main -- weregild
blood run weregild.gates.main -- --inv-map weregild weregild.model weregild.pdf weregild.cli weregild.billing weregild.store weregild.fuzz weregild.bench weregild.gates
blood bench weregild.bench
```
