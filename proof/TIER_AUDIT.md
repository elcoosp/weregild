# weregild — tier audit (LANE T2, WAVE 11, 2026-12-28)

Audit of `inv.toml`'s 27 invariants against the current tree (commit `537e2ce`, WAVE 10),
read-only. No registry entry was changed. Toolchain: Blood `0.0.25`, Z3 `5.5.0 - 64 bit`.
Artifact hashes were recomputed with `shasum -a 256` equivalent (SHA-256 over file bytes) and
compared verbatim with `artifact_hash` in `inv.toml`. Evidence counts were re-measured with
`sh proof/smt/run.sh` on the current tree: 24 SMT-LIB2 files, 178 obligations, all `unsat`,
0 failures. Twenty files / 134 obligations correspond to the hashed registry entries; the
other four files (44 obligations) are uncommitted work from a concurrent T1 lane for the
four invariants `inv.toml` still records at T2 (WER-08, WER-16, WER-19, WER-24) — see the
working-tree note in §1. The registry (`inv.toml`) is the authority for every tier below.

## 1. Tier, status, target and gate counts

| Tier | Count | INV-ids |
|---|---:|---|
| T0 | 6 | WER-03, WER-09, WER-10, WER-18, WER-20, WER-25 |
| T1 | 0 | — |
| T2 | 5 | WER-08, WER-16, WER-17, WER-19, WER-24 |
| T3 | 15 | WER-01, WER-02, WER-04, WER-05, WER-06, WER-07, WER-11, WER-12, WER-13, WER-14, WER-15, WER-22, WER-23, WER-26, WER-27 |
| T4 | 1 | WER-21 |

Target tiers: T0 x11 (WER-02/03/04/08/09/10/13/17/18/20/25), T1 x6 (WER-11/14/15/19/22/27),
T2 x5 (WER-16/21/23/24/26), T3 x5 (WER-01/05/06/07/12).

Statuses: enforced x6, modeled x4 (WER-08/16/17/19), proven x15, stated x2 (WER-21/24).
Gates: G0 x11, G1 x1, G2 x5, G3 x2, G4 x2, G5 x2, G6 x1, G7 x1, G8 x2.

Artifacts: 19 invariants carry an `artifact` + `artifact_hash`; all 19 files exist and **all
19 SHA-256 hashes match** the registry. The other 8 have `artifact = ""`
(WER-03, 09, 10, 18, 20, 21, 22, 25).

Extra artifacts: 28 `extra_artifacts` entries across 16 invariants; **all 28 files exist**.
They include the 20 `proof/smt/*.smt2` sources (15 invariants), 6 T1 contract summaries
(WER-01 x2, WER-04, WER-12, WER-13, WER-15), `proof/wer21_format.json` (WER-21) and the
duplicate `proof/wer05_audit_chain.json` on WER-05.

SMT evidence: 15 of 27 invariants cite at least one `proof/smt/*.smt2` file; the registry's
cited files are 20 files / 134 checks (`files=20 checks=134 failed=0` at commit `537e2ce`).

Working-tree note (concurrent lane, not in `inv.toml`): during this audit the shared
checkout also contained four uncommitted SMT-LIB2 files and a `docs/SMT_PROOFS.md` §8 from a
concurrent T1 lane — `wer08_parse.smt2` (9 checks), `wer16_pdf.smt2` (15),
`wer19_billing_conservation.smt2` (10), `wer24_cycle_geometry.smt2` (10), plus
`proof/smt/results_T1.json` — so `sh proof/smt/run.sh` on the tree reports
`files=24 checks=178 failed=0`. `inv.toml` had not been updated for those four at the time
of this audit; the rows below therefore keep WER-08/16/19/24 at T2 per the registry. When
that lane lands its `inv.toml` update, re-run this audit (the §4 lowering plans describe
what those files would discharge).

## 2. Per-invariant audit table

Legend: **Exists** = artifact file present; **Hash** = recomputed SHA-256 equals
`artifact_hash`; **Mech** = every named file/module/function in the `mechanism` string
exists in the current tree; **Extras** = all `extra_artifacts` present.

| INV | Tier | Target | Status | Gate | Artifact | Exists | Hash | Mech | Extras | Honesty flag |
|---|---|---|---|---|---|---|---|---|---|---|
| WER-01 | T3 | T3 | proven | G2 | `proof/wer01_conservation.json` | yes | match | yes | 3/3 | SMT model is manual; kernel linkage is the T2 differential + T1 `ensures` on `Invoice.totals` (present) |
| WER-02 | T3 | T0 | proven | G2 | `proof/wer02_idempotency.json` | yes | match | yes | 1/1 | SMT proof + FSM model; T0 target rests on call-site linearity (`OneShotKey`, `apply_once` exist) |
| WER-03 | T0 | T0 | enforced | G0 | — | n/a | n/a | yes | 0 | none (`Money<C>` type parameter) |
| WER-04 | T3 | T0 | proven | G2 | `proof/wer04_lifecycle.json` | yes | match | yes | 2/2 | SMT proof of the abstract transition table; `TypedInvoice` exists for the T0 path |
| WER-05 | T3 | T3 | proven | G7 | `proof/wer05_audit_chain.json` | yes | match | yes | 4/4 | SMT tamper proof assumes an injective hash (H-02); paper lemma L4 is still `mechanized: false`; artifact file also repeated in `extra_artifacts` |
| WER-06 | T3 | T3 | proven | G0 | `proof/wer06_rounding.json` | yes | match | yes | 2/2 | SMT unbounded QF_NIA covers the rounding function; paper lemma L2 still `mechanized: false`; `pkg/decimal` exactness is H-01 |
| WER-07 | T3 | T3 | proven | G0 | `proof/wer07_allocate.json` | yes | match | yes | 3/3 | SMT allocation proof for n=2..4 with symbolic weights; paper lemma L1 still `mechanized: false` |
| WER-08 | T2 | T0 | modeled | G0 | `proof/wer08_parse.json` | yes | match | yes | 0 | still T2 per `inv.toml`; concurrent uncommitted `proof/smt/wer08_parse.smt2` exists (not yet cited) |
| WER-09 | T0 | T0 | enforced | G0 | — | n/a | n/a | yes | 0 | none (`checked_add/sub/mul`, `div_rounded` in `pkg/decimal`) |
| WER-10 | T0 | T0 | enforced | G0 | — | n/a | n/a | yes | 0 | none (`weregild.gates` G0 scanner) |
| WER-11 | T3 | T1 | proven | G1 | `proof/wer11_vat.json` | yes | match | yes | 1/1 | SMT monotone/gross>=net assumes `net >= 0, bps >= 0`; T1 `ensures` on `vat.rule_for`/`table_valid` and `tax.breakdown` exist |
| WER-12 | T3 | T3 | proven | G3 | `proof/wer12_proration.json` | yes | match | yes | 2/2 | SMT bounds proof for all 7 modes; paper lemma L3 still `mechanized: false` |
| WER-13 | T3 | T0 | proven | G4 | `proof/wer13_usage.json` | yes | match | yes | 2/2 | SMT idempotency over map model; contracts listed |
| WER-14 | T3 | T1 | proven | G5 | `proof/wer14_fx.json` | yes | match | yes | 1/1 | SMT identity/error-bound proof; `to_target` identity `ensures` exists |
| WER-15 | T3 | T1 | proven | G8 | `proof/wer15_wire.json` | yes | match | yes | 2/2 | SMT structural round-trip model (n=0..3); contracts listed |
| WER-16 | T2 | T2 | modeled | G6 | `proof/wer16_pdf.json` | yes | match | yes | 0 | mechanism cites "external oracle residue T4" (H-03 `pkg/pdf`) but there is no T4 justification field; tier == target; concurrent uncommitted `proof/smt/wer16_pdf.smt2` exists (not yet cited) |
| WER-17 | T2 | T0 | modeled | G0 | `proof/wer17_trap_audit.json` | yes | match | yes | 0 | none (`docs/TRAP_AUDIT.md` exists) |
| WER-18 | T0 | T0 | enforced | G0 | — | n/a | n/a | yes | 0 | none |
| WER-19 | T2 | T1 | modeled | G2 | `proof/wer19_billing.json` | yes | match | **no** | 0 | mechanism claims "T1 ensures on totals", but `weregild.billing/billing.blood` contains no `ensures` clause; concurrent uncommitted `proof/smt/wer19_billing_conservation.smt2` exists (not yet cited) |
| WER-20 | T0 | T0 | enforced | G0 | — | n/a | n/a | yes | 0 | budget tests exist in `weregild.bench/budget_tests.blood` and `weregild/money_edge_tests.blood` |
| WER-21 | T4 | T2 | stated | G5 | — | n/a | n/a | yes | 1/1 | T4 justification present; glotte pin is `v0.4.0` in `package.lock`, `inv.toml`, `PROOF_HOLES.md` H-04 and `docs/CONTRACTS.md` (stale-version flag cleared) |
| WER-22 | T3 | T1 | proven | G2 | — | n/a | n/a | yes | 1/1 | numbering SMT file present; no `artifact`/`artifact_hash` recorded (unlike the other SMT-backed INVs) |
| WER-23 | T3 | T2 | proven | G4 | `proof/wer23_usage_pricing.json` | yes | match | yes | 1/1 | SMT monotonicity assumes `p1 <= p2` in volume mode (see §5); graduated monotone for all non-negative prices |
| WER-24 | T2 | T2 | stated | G3 | `proof/wer24_cycle.json` | yes | match | yes | 0 | tier == target; still T2 per `inv.toml`; concurrent uncommitted `proof/smt/wer24_cycle_geometry.smt2` exists (not yet cited) |
| WER-25 | T0 | T0 | enforced | G0 | — | n/a | n/a | yes | 0 | none (`weregild.gates/invmap_tests.blood` exists) |
| WER-26 | T3 | T2 | proven | G8 | `proof/wer26_store_atomic.json` | yes | match | yes | 1/1 | SMT crash-prefix model; `std.sys.Fs.write_atomic` used in `weregild.store/store.blood` |
| WER-27 | T3 | T1 | proven | G0 | `proof/wer27_add_algebra.json` | yes | match | yes | 1/1 | SMT commutativity/associativity; `weregild.model.ref_money_add` exists |

Additional metadata note: `proof/` also contains evidence not referenced from `inv.toml`:
`proof/wer06_boundaries.json`, `proof/z3_proofs.json`, `proof/smt/results_S{1,2,3}.json`,
`proof/smt/run.sh`, `proof/lemmas/index.json` and `proof/coag_campaign.json`. They are
supporting evidence, not per-invariant artifacts, and none is missing.

## 3. Honesty flags summary

1. **SMT models are manual abstractions; kernel linkage is T2.** Each `proof/smt/*.smt2`
   file proves a statement about an encoded model (transition table, journal rule, hash
   structure, integer arithmetic). Proving the model does not by itself prove the Blood
   kernel computes it: the model-to-kernel refinement assumption is discharged only by the
   T2 differential/FSM/exhaustive artifacts (`proof/wer*.json`, `weregild.model`) and the
   dependency assumptions in `PROOF_HOLES.md` (H-01 `decimal`, H-02 `merkle`, H-06
   `std.crypto`, H-07 `minor_units <= 28`, H-10 toolchain). Per-file assumptions are stated
   in `docs/SMT_PROOFS.md` §6.1 and §7. Tier T3 therefore means "the mathematical statement
   is machine-checked over unbounded integers under the stated encoding", not "the
   implementation is verified end to end".
2. **Paper-only T3 lemmas still named in 5 mechanism strings (WER-01/05/06/07/12).**
   `docs/LEMMAS.md` and `proof/lemmas/index.json` still state `mechanized: false` for L1–L5.
   Those five invariants are now T3 on the strength of the SMT proofs, not the paper lemmas;
   the mechanism text still mentions the algebraic/conservation lemma and should be read as
   naming the mathematical statement, not a checked proof term. No proof kernel exists in
   Blood 0.0.25 (`proof/lemmas/verify-assessment.md`).
3. **Claimed T1 contract absent from source (WER-19).** `weregild.billing/billing.blood`
   contains no `ensures` clause; the mechanism says "T1 ensures on totals". WER-19 is T2/T1
   and the target mechanism is incomplete.
4. **T4 external-oracle residue not registered as a field (WER-16).** The mechanism string
   cites a T4 external oracle (H-03 `pkg/pdf`), but WER-16 is T2/T2 with no
   `justification` field. It is a documentation gap, not a tier overstatement.
5. **Unreferenced evidence files.** `proof/wer06_boundaries.json`, `proof/z3_proofs.json`
   and `proof/smt/results_S{1,2,3}.json` exist and are consistent, but no `inv.toml` row
   names them. WER-22's SMT evidence is mounted only via `extra_artifacts` (its `artifact`
   field is empty while every other SMT-backed invariant carries a hashed artifact).
6. **Equal tier/target entries (WER-16, WER-24).** Both sit at T2/T2 with no recorded
   ratchet path; WER-23 and WER-26 are now T3/T2 (lowered from the tier), and WER-01/05/06/07/12
   are T3/T3. These are monotonic-residue stalls, not violations.
7. **Volume-tier pricing is not monotone in general (WER-23).** The z3 monotonicity result
   for `Volume` mode assumes non-decreasing unit prices (`p1 <= p2`). A unit price that
   drops at a tier boundary can make a larger quantity cost less. Graduated mode is monotone
   for all non-negative prices. The mechanism string and `docs/SMT_PROOFS.md` §7 state this
   assumption; consumers must not read WER-23 as unconditional volume monotonicity.

## 4. Remaining T2 items and T4 item, with concrete lowering plans

| INV | Now -> next tier | Concrete next mechanism |
|---|---|---|
| WER-08 parse | T2 -> T1, then T0 | Add an `ensures` on `Money.parse` (result scale == `minor_units`, and `parse(format(m)) == m` exact) to step to T1; to reach T0, restructure parse as a total table-driven scanner that returns `Option` and maps every reject to a declared error, then the artifact can retire to regression. |
| WER-16 PDF | T2 -> T1 | Add `ensures` on `pdf.page_count_for_rows` (`rows` → `ceil(rows / 32)` with the fixed capacity) and on the `Page N of M` numbering helper; keep the `pkg/pdf` structural oracle as the T2/T4 residue (H-03). |
| WER-17 totality | T2 -> T0 | Convert the reachable trap sites in `docs/TRAP_AUDIT.md` to table-driven guarded indexing/division helpers (no direct `[i]` or `/`); then add a token-level gate check that fails on direct indexing/division in library source (inflate the WER-25 gate self-tests). |
| WER-19 billing | T2 -> T1 | Add an `ensures` on `billing.run` (or on its `BillingOutcome` totals) stating `total == subtotal + tax` and minor-unit equality with the returned invoice; replay identity stays T2 until the key surface consumes a linear token. |
| WER-24 cycle geometry | T2 -> T1 | Add `ensures` on `Cycle.days` (`end >= start ==> days == end - start` with the saturating guard), `Cycle.contains`, and the trial/active/canceled transition functions; the exhaustive table stays as T2 regression. |
| WER-21 locale formatting | T4 -> T2 | Freeze the supported-locale golden table in-tree (per-currency digits plus fallback) and make the glotte oracle a build-time table generator; then bounded exhaustive T2 over tags/currencies without the external oracle in the runtime claim. |

Already lowered and not regressing (kept for the ratchet record): WER-01/02/04/05/06/07/11/12/13/14/15/22/23/26/27
are T3 with machine-checked SMT evidence (see §1/§2). The ratchet allows any tier to lower;
none of these targets is higher than its current tier in a way that violates the ratchet.

## 5. SMT proof ledger (re-measured in this lane)

`sh proof/smt/run.sh` (Z3 `5.5.0 - 64 bit`): at registry commit `537e2ce`, 20 files, 134
checks, 0 failed, every answer `unsat`. This includes the 7 files / 21 checks added by W9
and the 13 files / 113 checks added by W10. On the working tree as audited, the concurrent
T1 lane's four extra files bring the runner to `files=24 checks=178 failed=0`; those four
rows are marked † and are not yet referenced by `inv.toml`.

| INV | files | checks | status |
|---|---:|---:|---|
| WER-01 | 1 | 6 | unsat |
| WER-02 | 1 | 10 | unsat |
| WER-04 | 1 | 8 | unsat |
| WER-05 | 3 | 39 | unsat |
| WER-06 | 2 | 5 | unsat |
| WER-07 | 3 | 12 | unsat |
| WER-11 | 1 | 2 | unsat |
| WER-12 | 1 | 2 | unsat |
| WER-13 | 1 | 11 | unsat |
| WER-14 | 1 | 4 | unsat |
| WER-15 | 1 | 7 | unsat |
| WER-22 | 1 | 6 | unsat |
| WER-23 | 1 | 6 | unsat |
| WER-26 | 1 | 9 | unsat |
| WER-27 | 1 | 7 | unsat |
| WER-08 † | 1 | 9 | unsat (uncommitted, not in `inv.toml`) |
| WER-16 † | 1 | 15 | unsat (uncommitted, not in `inv.toml`) |
| WER-19 † | 1 | 10 | unsat (uncommitted, not in `inv.toml`) |
| WER-24 † | 1 | 10 | unsat (uncommitted, not in `inv.toml`) |
| **Total** | **24** | **178** | **0 sat / 0 unknown / 0 failed** |

## 6. Commands and measured facts used

```sh
export PATH="$HOME/.blood/bin:$PATH"

# artifact hashes vs inv.toml (19 artifact rows, all match; 28 extras exist)
shasum -a 256 proof/wer*.json

# SMT proofs (registry files: 20 files / 134 checks at 537e2ce; current tree with the
# concurrent T1 lane's four extra files: 24 files / 178 checks)
sh proof/smt/run.sh
#   solver: Z3 version 5.5.0 - 64 bit
#   files=24 checks=178 failed=0

# gates / suite (isolated store)
blood --db /tmp/wg-T2-db check
#   ok: check
blood --db /tmp/wg-T2-db lint
#   ok: 0 lint findings
blood --db /tmp/wg-T2-db test
#   ok listed=0 picked=496 executed=496 passed=496 failed=0 skipped=0 refused=0
blood --db /tmp/wg-T2-db run weregild.gates.main -- weregild
#   G0 no-float: OK (43 files scanned)
blood --db /tmp/wg-T2-db run weregild.gates.main -- --api-coverage weregild
#   API coverage gate: OK (148/148 public functions mapped, 148 entries, 0 uncovered, 0 stale)
blood --db /tmp/wg-T2-db run weregild.gates.main -- --inv-map \
  weregild weregild.model weregild.pdf weregild.cli weregild.billing \
  weregild.store weregild.fuzz weregild.bench weregild.gates
#   INV-id gate: OK (496 tests scanned)
```

No file outside the T2 lane was modified. `inv.toml` was not edited.
