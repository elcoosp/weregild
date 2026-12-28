# weregild — tier audit (LANE O4, 2026-12-28)

Audit of `inv.toml`'s 27 invariants against the current tree, read-only. No registry
entry was changed. Toolchain: Blood `0.0.25`, workspace member set as of WAVE 8.
Artifact hashes were recomputed with `shasum -a 256 <artifact>` and compared verbatim
with `artifact_hash` in `inv.toml`.

## 1. Tier, status and target counts

| Tier | Count | INV-ids |
|---|---:|---|
| T0 | 6 | WER-03, WER-09, WER-10, WER-18, WER-20, WER-25 |
| T1 | 0 | — |
| T2 | 20 | WER-01, 02, 04, 05, 06, 07, 08, 11, 12, 13, 14, 15, 16, 17, 19, 22, 23, 24, 26, 27 |
| T3 | 0 | — |
| T4 | 1 | WER-21 |

Target tiers: T0 x11 (WER-02/03/04/08/09/10/13/17/18/20/25), T1 x6 (WER-11/14/15/19/22/27),
T2 x5 (WER-16/21/23/24/26), T3 x5 (WER-01/05/06/07/12).

Statuses: modeled x15, enforced x6, stated x6. Gates: G0 x11, G1 x1, G2 x5, G3 x2,
G4 x2, G5 x2, G6 x1, G7 x1, G8 x2.

Artifacts: 19 invariants carry an `artifact` + `artifact_hash`; all 19 artifact files
exist and **all 19 SHA-256 hashes match** the registry. The other 8 have
`artifact = ""` (WER-03, 09, 10, 18, 20, 21, 22, 25).

## 2. Per-invariant audit table

Legend: **Exists** = artifact file present; **Hash** = recomputed SHA-256 equals
`artifact_hash`; **Mech** = every named file/module/function in the `mechanism` string
exists in the current tree.

| INV | Tier | Target | Status | Gate | Artifact | Exists | Hash | Mech | Honesty flag |
|---|---|---|---|---|---|---|---|---|---|
| WER-01 | T2 | T3 | modeled | G2 | `proof/wer01_conservation.json` | yes | match | yes | mechanism names a T3 algebraic lemma; `docs/LEMMAS.md` L5 is paper-only, not machine-checked |
| WER-02 | T2 | T0 | modeled | G2 | `proof/wer02_idempotency.json` | yes | match | yes | T0 target rests on call-site linearity (`OneShotKey`, `apply_once` exist); the book-mutation history itself is still T2 |
| WER-03 | T0 | T0 | enforced | G0 | — | n/a | n/a | yes | none (entailed by `Money<C>` type parameter) |
| WER-04 | T2 | T0 | modeled | G2 | `proof/wer04_lifecycle.json` | yes | match | yes | none (`weregild/typed_invoice.blood` exists) |
| WER-05 | T2 | T3 | modeled | G7 | `proof/wer05_audit_chain.json` | yes | match | yes | T3 lemma L4 is paper-only in `docs/LEMMAS.md` (`mechanized: false`) |
| WER-06 | T2 | T3 | modeled | G0 | `proof/wer06_rounding.json` | yes | match | yes | T3 lemma L2 is paper-only (`mechanized: false`) |
| WER-07 | T2 | T3 | modeled | G0 | `proof/wer07_allocate.json` | yes | match | yes | T3 lemma L1 is paper-only (`mechanized: false`) |
| WER-08 | T2 | T0 | modeled | G0 | `proof/wer08_parse.json` | yes | match | yes | none (`Decimal.parse_exact` exists in `weregild/money.blood`) |
| WER-09 | T0 | T0 | enforced | G0 | — | n/a | n/a | yes | none (`checked_add/sub/mul`, `div_rounded` exist) |
| WER-10 | T0 | T0 | enforced | G0 | — | n/a | n/a | yes | none (`weregild.gates` scanner exists) |
| WER-11 | T2 | T1 | modeled | G1 | `proof/wer11_vat.json` | yes | match | yes | none (`ensures` on `vat.rule_for`/`table_valid` and `tax.breakdown` exist) |
| WER-12 | T2 | T3 | modeled | G3 | `proof/wer12_proration.json` | yes | match | yes | T3 lemma L3 is paper-only (`mechanized: false`); `proof/wer12_contracts.json` exists and is listed |
| WER-13 | T2 | T0 | modeled | G4 | `proof/wer13_usage.json` | yes | match | yes | `proof/wer13_usage_contracts.json` exists in `proof/` but is not listed in `extra_artifacts` |
| WER-14 | T2 | T1 | modeled | G5 | `proof/wer14_fx.json` | yes | match | yes | none (`to_target` identity `ensures` exists in `weregild/fx.blood`) |
| WER-15 | T2 | T1 | modeled | G8 | `proof/wer15_wire.json` | yes | match | yes | `proof/wer15_wire_contracts.json` exists in `proof/` but is not listed in `extra_artifacts` |
| WER-16 | T2 | T2 | modeled | G6 | `proof/wer16_pdf.json` | yes | match | yes | mechanism cites "external oracle residue T4" but there is no T4 justification/entry for the oracle; tier == target |
| WER-17 | T2 | T0 | modeled | G0 | `proof/wer17_trap_audit.json` | yes | match | yes | none (`docs/TRAP_AUDIT.md` exists) |
| WER-18 | T0 | T0 | enforced | G0 | — | n/a | n/a | yes | none |
| WER-19 | T2 | T1 | modeled | G2 | `proof/wer19_billing.json` | yes | match | partial | mechanism claims "T1 ensures on totals", but `weregild.billing/billing.blood` contains no `ensures` clause |
| WER-20 | T0 | T0 | enforced | G0 | — | n/a | n/a | yes | none (`weregild.bench/budget_tests.blood` and `weregild/money_edge_tests.blood` exist) |
| WER-21 | T4 | T2 | stated | G5 | — | n/a | n/a | yes | T4 justification present; **stale version**: justification says `glotte v0.3.0`, mechanism says `v0.4.0`, `package.lock` pins `v0.4.0`, `PROOF_HOLES.md` H-04 says `v0.3.0`, `docs/CONTRACTS.md` says `v0.2.1` |
| WER-22 | T2 | T1 | stated | G2 | — | n/a | n/a | partial | mechanism claims "T1 ensures on `next_number` format", but `InvoiceBook.next_number` in `weregild/invoice.blood` has no `ensures` clause; no artifact |
| WER-23 | T2 | T2 | stated | G4 | `proof/wer23_usage_pricing.json` | yes | match | yes | tier == target (no lowering pressure recorded) |
| WER-24 | T2 | T2 | stated | G3 | `proof/wer24_cycle.json` | yes | match | yes | tier == target |
| WER-25 | T0 | T0 | enforced | G0 | — | n/a | n/a | yes | none (`weregild.gates/invmap_tests.blood` exists) |
| WER-26 | T2 | T2 | stated | G8 | `proof/wer26_store_atomic.json` | yes | match | yes | tier == target; `std.sys.Fs.write_atomic` is used in `weregild/store/store.blood` |
| WER-27 | T2 | T1 | stated | G0 | `proof/wer27_add_algebra.json` | yes | match | yes | none (`weregild.model.ref_money_add` exists) |

Additional metadata note: `proof/` contains five `*_contracts.json` T1 artifacts
(`wer01_contracts`, `wer01_invoice_contracts`, `wer12_contracts`, `wer13_usage_contracts`,
`wer15_wire_contracts`); only two are referenced from `inv.toml` `extra_artifacts`
(WER-01 lists `wer01_contracts.json`, WER-12 lists `wer12_contracts.json`). The other four
exist and match their mechanisms but have no hash in the registry.

## 3. Honesty flags summary

1. **Paper-only T3 lemmas presented in mechanism strings (WER-01/05/06/07/12).**
   `docs/LEMMAS.md` and `proof/lemmas/index.json` state `mechanized: false` for all five
   L1–L5; the tiers are correctly left at T2 and targets at T3, but the mechanism text
   reads as if a T3 lemma were discharged. No proof kernel exists in Blood 0.0.25
   (`proof/lemmas/verify-assessment.md`).
2. **Claimed T1 contracts that are absent from source (WER-19, WER-22).**
   `weregild.billing/billing.blood` has no `ensures`; `InvoiceBook.next_number` has no
   `ensures`. Both have target T1, so the lowering mechanism is incomplete.
3. **Stale dependency version references (WER-21).** glotte is pinned `v0.4.0`;
   `inv.toml` justification and `PROOF_HOLES.md` H-04 still say `v0.3.0`;
   `docs/CONTRACTS.md` says `v0.2.1`. T4 justification is present.
4. **T4 external-oracle residue not registered (WER-16).** The mechanism string mentions
   an external-oracle T4 residue (H-03 `pkg/pdf`), but INV-16 is T2/T2 with no T4
   justification field.
5. **Unlisted contract artifacts (WER-13, WER-15, plus WER-01 invoice contracts).**
   Files exist under `proof/` with no `extra_artifacts` entry or hash in `inv.toml`.
6. **Equal tier/target entries (WER-16, WER-23, WER-24, WER-26).** No ratchet path is
   recorded; these are the monotonic-residue stalls rather than violations.

## 4. Tier-lowering candidates (next concrete mechanism)

| Analysis part | Current -> next tier | Concrete next mechanism |
|---|---|---|
| WER-22 numbering | T2 -> T1 | Add an `ensures` on `InvoiceBook.next_number` stating the output is `PREFIX-` followed by at least 6 zero-padded decimal digits and that `book.seq` advanced by exactly 1; then T1. |
| WER-19 billing totals | T2 -> T1 | Add `ensures` on `billing.run` for `total == subtotal + tax` and minor-unit equality on the returned invoice (the replay identity stays T2); then T1. |
| WER-23 usage pricing | T2 -> T1 | Add `ensures` on `UsageLedger.total_between` (non-negative exact decimal and monotone in the window) and on `rate` (line count matches the positive-quantity rule); then T1. |
| WER-24 cycle geometry | T2 -> T1 | Add `ensures` on `Cycle.days` (`end >= start ==> days == end - start` with saturating bounds guard), `Cycle.contains`, and the status transition functions; then T1. |
| WER-27 add algebra | T2 -> T1 | State commutativity directly as an `ensures` clause on `Money.add` using the existing `dec_add_eq` limb helper (`dec_add_eq(a,b,r) && dec_add_eq(b,a,r)`), and associativity by the same helper where both sides are in scope; then T1. |
| WER-02 idempotency | T2 -> T0 | Make `InvoiceBook.apply_once` the only public command surface taking `OneShotKey` and keep the journal check inside it; once every mutating entry point requires a fresh linear key, the call-site T0 theorem covers the book too. |
| WER-04 lifecycle | T2 -> T0 | Route `InvoiceBook` commands through the existing `TypedInvoice<C, S>` phantom state (draft/issued/paid/void) so illegal transitions become compile errors, and keep the FSM artifact as T2 regression. |
| WER-08 parse | T2 -> T0 | Replace the exhaustive grammar artifact with a total `parse_exact` wrapper whose `fails` surface is closed by construction (a checked parser table with `Option` return -> declared error), then T0. |
| WER-13 usage | T2 -> T0 | Expose ingestion through a keyed idempotency token (same pattern as `OneShotKey`) so duplicate/conflict outcomes are a compile-time usage rule, keeping the sequence model as T2. |
| WER-17 totality | T2 -> T0 | Convert the audited trap sites to table-driven guarded indexing/division helpers (no direct `[i]` or `/` on reachable paths); the gate scanner then enforces the T0 shape. |
| WER-01/05/06/07/12 T3 | T2 -> T3 | Blocked: Blood 0.0.25 has no proof kernel (see `proof/lemmas/verify-assessment.md`). Next step is mechanizing the five paper lemmas in a proof assistant outside the toolchain and checking in the proof terms; until then T2 stands. |
| WER-21 locale formatting | T4 -> T2 | Freeze the supported-locale golden table in-tree (per currency digits and fallback) and make the glotte oracle a build-time table generator; then bounded exhaustive T2 over tags/currencies with the external oracle no longer in the runtime claim. |
| WER-16/23/24/26 stalls | T2 -> T1/T3 | Add contract clauses first (T1) for the deterministic halves; PDF page-count/xref and store atomicity remain T2/T4 until a kernel/oracle story exists. |

## 5. Commands and measured facts used

```sh
export PATH="$HOME/.blood/bin:$PATH"
shasum -a 256 proof/wer*.json      # 19/19 match inv.toml artifact_hash
blood --db /tmp/wg-O4-db test weregild.fuzz    # 6 passed
blood --db /tmp/wg-O4-db check weregild.fuzz   # ok
blood --db /tmp/wg-O4-db lint weregild.fuzz    # 0 findings
```

No file outside this lane was modified. `inv.toml` was not edited.
