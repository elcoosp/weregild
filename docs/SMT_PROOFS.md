# weregild — SMT machine-checked proofs

Status snapshot: 2026-12-31, Z3 `5.5.0` (64-bit), Blood `0.0.29`.
Machine-readable results: `proof/z3_proofs.json`. SMT-LIB2 sources: `proof/smt/`.
Runner: `sh proof/smt/run.sh`.

This lane adds machine-checked SMT proofs for the arithmetic core of WER-06,
WER-07, WER-11 and WER-12. They are **unbounded integer** proofs (`QF_NIA` over
`Z`), not bitvector proofs and not bounded enumerations; every quantified
statement is proved over all integers in the stated domain (see §4 for the
overflow caveat). All 275 `(check-sat)` obligations across the 41-file suite answer `unsat`.

## 1. What is proved

| INV | file | checks | statement |
|---|---|---:|---|
| WER-06 | `proof/smt/wer06_rounding_half_even.smt2` | 4 | Half-even rounding is a function; error `\|P − N/D\| ≤ 1/2`; exact ties `2R = D` choose an even neighbour; integer fixed point `N = D·K ⇒ P = K`. |
| WER-06 | `proof/smt/wer06_rounding_monotonic.smt2` | 1 | For `a ≥ 0`, `t > 0`, `0 ≤ k1 ≤ k2`: `round_div(a·k1, t) ≤ round_div(a·k2, t)` in all seven rounding modes. |
| WER-07 | `proof/smt/wer07_allocate_n2.smt2` | 4 | n=2 general largest-remainder allocation: leftover `L ∈ [0,n)`; signed shares sum exactly to the total `A`; for `A ≥ 0` each share is `floor` or `ceil`; selected remainders outrank unselected (ties to lower index). |
| WER-07 | `proof/smt/wer07_allocate_n3.smt2` | 4 | Same for n=3. |
| WER-07 | `proof/smt/wer07_allocate_n4.smt2` | 4 | Same for n=4. |
| WER-07 | `proof/smt/wer07_allocate_n5.smt2` | 4 | Same for n=5 (see §2.3 and §9 for the rank-key encoding). |
| WER-07 | `proof/smt/wer07_allocate_n6.smt2` | 4 | Same for n=6. |
| WER-07 | `proof/smt/wer07_allocate_n7.smt2` | 4 | Same for n=7. |
| WER-07 | `proof/smt/wer07_allocate_n8.smt2` | 4 | Same for n=8. |
| WER-07 | `proof/smt/wer07_allocate_n9.smt2` | 4 | Same for n=9. |
| WER-11 | `proof/smt/wer11_tax_monotone.smt2` | 2 | `gross = net + round(net·bps/10000)`: `gross ≥ net` for `net ≥ 0, bps ≥ 0`; `gross` is non-decreasing in `net`; every rounding mode. |
| WER-12 | `proof/smt/wer12_proration_bounds.smt2` | 2 | For `amount A ≥ 0`, `total T > 0`, `0 ≤ kept K ≤ T`: `0 ≤ round(A·K/T) ≤ A`; full-period identity `round(A·T/T) = A` (`K = T`); every rounding mode. |

Total for the whole current suite: 40 files, 269 obligations, 0 `sat`, 0 `unknown`.
The table above lists the arithmetic-core files (WER-06/07/11/12); later lanes add WER-01,
02, 04, 05, 08, 13-16, 19, 22, 23, 24, 26-31, 34, 37, 38 and 40 files with the same `unsat` outcome.

## 2. Encoding and assumptions

All files use `(set-logic QF_NIA)` and `(set-option :random-seed 0)`. Every
`:random-seed` is fixed for deterministic runs; Z3 5.5.0 prints one line per
`(check-sat)`.

### 2.1 Euclidean quotient and remainder

For a numerator `N` and denominator `D > 0`, the model introduces integers `Q`,
`R` with

```
N = D·Q + R        and        0 ≤ R < D.
```

This is the unique Euclidean division, so no solver division operator is
assumed. It matches `weregild.model.ref_div_round` (`weregild.model/model.blood`):
`Q` is the floor quotient, `R` the non-negative remainder.

### 2.2 Rounding modes

`M ∈ {0,1,2,3,4,5,6}` encodes the seven `decimal.Rounding` modes in the order
`HalfEven, HalfAwayFromZero, HalfTowardZero, TowardZero, AwayFromZero, Ceiling,
Floor`. The rounded value is `P = Q + inc`; for a non-negative numerator the
seven modes reduce to the following exact increments (`T` is the denominator):

| M | mode | `inc` |
|---:|---|---|
| 0 | HalfEven | `1` if `2R > T`; if `2R = T` then `Q mod 2`; else `0` |
| 1 | HalfAwayFromZero | `1` if `2R ≥ T`, else `0` |
| 2 | HalfTowardZero | `1` if `2R > T`, else `0` |
| 3 | TowardZero | `0` |
| 4 | AwayFromZero | `1` if `R > 0`, else `0` |
| 5 | Ceiling | `1` if `R > 0`, else `0` |
| 6 | Floor | `0` |

For WER-06 half-even (`M = 0`) the numerator `N` may be any integer; `Q` and
`R` are still Euclidean with `R ≥ 0`, and the parity test is `Q mod 2`.
For WER-06 monotonicity, WER-11 and WER-12 the claims are stated on
non-negative numerators (`a ≥ 0, k ≥ 0`; `net ≥ 0, bps ≥ 0`; `A ≥ 0, K ≥ 0`),
where the table above is exact for all seven modes. WER-11's `gross ≥ net`
claim needs `net ≥ 0`; with a negative net the tax is negative and the
inequality would be reversed, so that domain is explicit.

### 2.3 Allocation model (WER-07)

Inputs are a signed total `A ∈ Z` and non-negative weights `w_i ∈ Z` with
`W = Σ w_i > 0`. With `mag = |A|`, `p_i = mag·w_i`, Euclidean division
`p_i = W·q_i + r_i`, `0 ≤ r_i < W`, `L = mag − Σ q_i`. Index `i` is ranked
better than `j` iff `r_i > r_j` or (`r_i = r_j` and `i < j`), and `e_i = 1`
iff `L > b_i` where `b_i` is the number of indices ranked better than `i`
(i.e. top-`L` remainders, ties to lower index). Shares for the sign of `A` are
`s_i = q_i + e_i` (negated when `A < 0`).

For n ≥ 5 the proofs use an equivalent linear rank key `K_i = n·r_i + (n-1-i)`:
`K_i > K_j` iff `r_i > r_j`, or `r_i = r_j` and `i < j`, so `b_i = Σ_{j≠i} [K_j > K_i]`
is the same count. They also assert `W·L = Σ r_i`, which is *entailed* by the division
constraints (`W·mag = Σ p_i = W·Σ q_i + Σ r_i`), so the model set is unchanged; it gives
z3 the multiplication-free form of the leftover identity. Both changes are logically
equivalences that let n=5..9 decide within the time budget.

The four obligations per n are: `0 ≤ L < n`; `Σ s_i = A`; for `A ≥ 0`,
`q_i ≤ s_i ≤ q_i + 1`; and remainder ordering (if `e_i = 1` and `e_j = 0`
then `i` outranks `j`). The weights are symbolic (not fixed), so the proof
covers every weight vector with any positive total weight for that n.

### 2.4 No model dependency

None of the proofs mentions `weregild.model`, the Blood compiler, or any
implementation function. They are direct statements about integer rounding
and allocation.

## 3. How to rerun

```sh
sh proof/smt/run.sh
```

The runner uses `Z3=/opt/homebrew/bin/z3` when present (override with the `Z3`
environment variable or a `z3` on `PATH`), runs every `proof/smt/*.smt2`, checks
that each `(check-sat)` answer is exactly `unsat`, and exits non-zero on any
`sat`, `unknown`, error or missing answer. The expected tail is:

```
solver: Z3 version 5.5.0 - 64 bit
unsat wer07_allocate_n2.smt2 (4 checks)
...
unsat wer07_allocate_n8.smt2 (4 checks)
unsat wer07_allocate_n9.smt2 (4 checks)
...
files=40 checks=269 failed=0
```

An individual file can also be checked with
`/opt/homebrew/bin/z3 proof/smt/<file>.smt2`; every printed line must be
`unsat`. Each file is run under `z3 -T:${Z3_TIMEOUT:-1500}` (a hard 1500 s
per-file timeout by default, so a regression cannot hang the suite; a timeout prints
`unknown` and fails the runner). `proof/z3_proofs.json` records the earlier
arithmetic-core snapshot with the `Z3 version 5.5.0 - 64 bit` solver string; the
WER-07 n=2..8 counts and encoding are also recorded in `proof/wer07_allocate.json`.

## 4. Relation to the T2 differential artifacts

The existing T2 artifacts — `proof/wer06_rounding.json`,
`proof/wer07_allocate.json`, `proof/wer11_vat.json`,
`proof/wer12_proration.json` — are bounded exhaustive/sampled **differentials**
of the Blood implementation (`weregild`, `weregild.model`) against the slow
integer reference model. They establish implementation-to-model agreement on
finite domains.

These SMT artifacts are a separate, model-independent layer: they discharge
the mathematical statements of the lemmas L1 (allocation), L2 (rounding) and
L3 (proration) over unbounded integers, without trusting `weregild.model` or
any bounded enumeration. They are the machine-checked counterpart of the
paper-only lemmas in `docs/LEMMAS.md`, for the arithmetic core only. They do
not edit `inv.toml` and do not by themselves change a tier; the registry and
gate files remain owned by the corresponding lanes. The implementation link
still relies on the T2 differentials and on the dependency assumptions in
`PROOF_HOLES.md` (H-01 exact `pkg/decimal`, H-07 `minor_units ≤ 28`, H-10
pinned toolchain).

## 5. Domain caveats, stated precisely

- **Unbounded `Z`, not 64-bit bitvectors.** The statements are proved over
  unbounded integers, which is stronger than any fixed-width bitvector domain.
  The only implementation caveat is overflow: any `Money`/`Int` arithmetic
  overflow fails `std.Overflow` (WER-09) rather than wrapping, so every
  successful call is an in-range integer and satisfies the proved statement.
  No overflow case is silently modeled.
- **WER-11 domain:** `net ≥ 0` and `bps ≥ 0`. `gross ≥ net` is false for a
  negative net (the tax rounds negative as well), so the non-negative domain
  is part of the claim.
- **WER-06 monotonicity domain:** `a ≥ 0`, `t > 0`, `0 ≤ k1 ≤ k2`; this is
  the proration/scaling direction. The half-even function proof itself uses
  arbitrary signed `N`.
- **Solver version:** results are from Z3 `5.5.0` (`/opt/homebrew/bin/z3`);
  the runner's output and `proof/z3_proofs.json` carry that exact string.
- **No hidden counterexample:** any `sat` result would be printed by
  `run.sh` with a non-zero exit and must be reported rather than masked. The
  recorded run has none.

## 6. Lane S1 additions: WER-01, WER-04, WER-22

Lane S1 adds three SMT-LIB2 files (20 obligations total), all `unsat` under
Z3 `5.5.0 - 64 bit`; `proof/smt/results_S1.json` records the per-file counts.
`proof/smt/run.sh` already globs `proof/smt/*.smt2`, so these files are picked
up automatically with no runner change.

| INV | file | checks | statement |
|---|---|---:|---|
| WER-01 | `proof/smt/wer01_conservation.smt2` | 6 | Over unbounded integers: `gross_i = net_i + tax_i`, `subtotal = Σ net_i`, `tax = Σ tax_i`, `total = Σ gross_i` imply `total = subtotal + tax` for n = 1..4 symbolic lines; plus a rounded-line model where `net_i = round_half_even(unit_i·qty_i)` (single rounding) and `tax_i = round_half_even(net_i·bps_i/10000)`, giving `gross_i = net_i + tax_i` and two-line conservation exactly. |
| WER-04 | `proof/smt/wer04_lifecycle.smt2` | 8 | `next(state, command, has_lines, has_number)` encodes the `weregild/invoice.blood` transition relation and error codes exactly: Paid is absorbing with `AlreadyPaid` on Pay and `InvalidTransition` elsewhere; Void is absorbing; no successful one-step or two-step transition from a non-Draft state reaches Draft; a bounded ranking function (`Draft=0, Issued=1, Paid=2, Void=3`) is non-decreasing and strictly increases after leaving Draft (unbounded induction, hence no path of length ≤ 8 returns to Draft); Issue succeeds only if `has_lines ∧ has_number`, with `EmptyInvoice` checked before `MissingNumber`; remaining documented error rows match. |
| WER-22 | `proof/smt/wer22_numbering.smt2` | 6 | Unbounded counter starting at 0 with `next_seq(s) = s + 1`: strictly increasing, gap exactly 1, and for `0 ≤ a < b`, `seq(b) − seq(a) = b − a > 0`. Bounded format check over the six zero-padded digits for 0..12: injective body (`a < b ⇒ bodies differ`), all six positions are digits 0..9, and the rendered digits for 1..12 match `INV-000001`..`INV-000012` from the kernel tests. |

### 6.1 Model-to-source refinement assumption

Each SMT model is a manual, faithful abstraction of the corresponding Blood
kernel; the proofs establish the mathematical claims *about those models*, so
the link back to the implementation is an explicit refinement assumption:

- **WER-01.** `weregild/invoice.blood::Invoice.totals` accumulates each
  line's `net` and `tax` with exact checks and computes `total =
  add(subtotal, tax)`; each `Money` amount is an exact integer count of minor
  units (`minor_units ≤ 28`, no binary float), so the integer model `net_i`,
  `tax_i`, `gross_i` is exact whenever no overflow occurs (an overflow is a
  declared `std.Overflow` failure, WER-09). `LineItem.net` and
  `LineItem.tax` each round once HalfEven; the rounded-line model reuses the
  exact Euclidean quotient/remainder encoding of the WER-06 half-even
  function proved in `wer06_rounding_half_even.smt2`. What is *not* re-proved
  here is that Blood's `decimal`/`Money.mul` implementation computes that
  exact rounding; that is covered by the T2 differential artifacts and
  `PROOF_HOLES.md` assumptions (H-01, H-07, H-10).
- **WER-04.** The state/command/error abbreviations in
  `wer04_lifecycle.smt2` were transcribed line by line from the four
  `Invoice.{add_line,issue,pay,void}` match arms in
  `weregild/invoice.blood`, including guard order (empty-lines before
  missing-number) and exact error variants. The abstraction collapses lines
  and number to the two booleans `has_lines` / `has_number` (AddLine from
  Draft sets `has_lines`, other commands preserve them), which is the same
  16-state abstraction as `FSM_TRANSITIONS` in `weregild/fsm_model_tests.blood`.
  Cross-check: the 64-row kernel table and FSM tests were replayed and passed
  (`blood --db /tmp/wg-S1-db test weregild -k "WER-04" -k "numbering"`, 7/7
  tests, 0 failed), and `proof/wer04_lifecycle.json` records the same
  reachable-set/absorbing facts at T2.
- **WER-22.** `InvoiceBook.seq` starts at 0 and `next_number` does
  `seq += 1` before formatting, so `seq(k) = k` in the unbounded model. The
  formatter prints `PREFIX-` plus zero padding to width 6 when the decimal
  body has fewer than 6 digits; the SMT digit functions `p1..p6` are the
  explicit decimal digit vector of that output for 0..999 (not a solver
  string theory). Injectivity is bounded to 0..12 because the formatting
  branch is only needed there for the stated WER-22 domain and the kernel
  test covers 1..12; the unbounded increasing/gap-free claims are proved for
  all non-negative integers. Cross-check: the 1..12 expected strings in
  `weregild/invoice_edge_tests.blood` are asserted digit-by-digit in Claim 5
  and the numbering kernel tests passed in the same isolated run.

Caveats: same unbounded-Z/no-overflow caveat as §5; WER-04 operates on the
documented abstract guards, not on real `Vec` length or string emptiness, and
the WER-04 transition relation models `InvoiceCommand` (`Issue/Pay/Void`) plus
`AddLine` directly rather than `InvoiceBook.apply`'s idempotency journal
(which is WER-02). WER-22's format injectivity is bounded to 0..12. The full
runner was executed after adding these files and reported every file `unsat`
and `failed=0`.

## 7. Wave 10 additions and honest caveats

- Added: `wer01_conservation`, `wer02_idempotency`, `wer04_lifecycle`, `wer05_audit_tamper_n{2,3,4}`,
  `wer13_usage_idempotency`, `wer14_fx_identity_bounds`, `wer15_wire_roundtrip`,
  `wer22_numbering`, `wer23_tier_rating`, `wer26_store_atomic`, `wer27_add_algebra`.
  `sh proof/smt/run.sh`: 20 files, 134 checks, all `unsat`.
- Refinement assumption: each SMT model encodes the kernel's logic (transition table, journal
  rule, hashing structure); the kernel-to-model linkage is the T2 differential/FSM/exhaustive
  artifacts, and the model-to-source assumptions are stated per file.
- **Volume tier pricing is not monotonic in general**: when the unit price drops at a tier
  boundary (for example cap 10 at 1.00, cap 20 at 0.01) a larger quantity can cost less. The
  z3 monotonicity result for volume mode therefore assumes `p1 <= p2`; graduated pricing is
  monotone for all non-negative prices. Consumers relying on non-decreasing bills must enforce
  non-decreasing volume prices.
- Hash collision resistance (SHA-256) and decimal exactness remain dependency axioms
  (`PROOF_HOLES.md` H-01, H-02, H-06).

## 8. Lane T1 additions: WER-24, WER-08, WER-19, WER-16

Lane T1 adds four SMT-LIB2 files (44 obligations total), all `unsat` under
Z3 `5.5.0 - 64 bit`; `proof/smt/results_T1.json` records the per-file counts
and `sh proof/smt/run.sh` reports `files=24 checks=178 failed=0`.

| INV | file | checks | statement |
|---|---|---:|---|
| WER-24 | `proof/smt/wer24_cycle_geometry.smt2` | 10 | Over unbounded integers for valid half-open cycles `[start, end)`: `days >= 0`, and `days >= 1` when non-empty; `0 <= overlap(a,b) <= min(days(a), days(b))`; overlap symmetric; a day contained in both cycles implies `overlap >= 1`; disjoint cycles have zero overlap; saturating subtraction on a valid `i64` range is non-negative, and a `Cycle.new`-accepted range keeps `end - start` inside `i64`, so the exact subtraction model matches the implementation. |
| WER-08 | `proof/smt/wer08_parse.smt2` | 9 | Bounded digit grammar encoded at the integer level (`sign`, 1..6 integer digits, 0..2 fraction digits): parse-format-parse round-trips for EUR fixed 2-decimal rendering at k = 0, 1, 2; formatting is canonical (zero-padded to 2 fraction digits), stays inside the digit bounds, canonicalises zero to `0.00`, and is injective on the value range; a third fractional digit with non-zero last digit is inexact at EUR scale. Empty, sign-only, bare-dot and non-digit tokens are outside the accepted language (stated precisely in the file header). |
| WER-19 | `proof/smt/wer19_billing_conservation.smt2` | 10 | Composes WER-01 invoice totals with the WER-02 2-key journal model: for n = 1..3 symbolic lines `run()` totals equal invoice totals and `total = subtotal + tax`; a recorded key replays its recorded totals and leaves journal length, keys and payloads unchanged; a fresh key is recorded once; applying the same key twice replays the first outcome; two distinct keys occupy distinct slots and each replays its own totals; replay ignores the new request's amounts; recorded conserving totals replay conserving. |
| WER-16 | `proof/smt/wer16_pdf.smt2` | 15 | Structural xref core of `build_pages` for k = 1..5: accumulating object lengths from a non-negative start with positive block lengths gives strictly increasing offsets (prefix-sum lemma), `o_k` and `xref_offset` equal the summed lengths, and xref entries equal `o_i`, are distinct and strictly ordered before `startxref`, so following `startxref` reads exactly k objects in order. |

Caveats (same discipline as §5): these are unbounded-integer statements about
manual abstractions of the kernels; the model-to-source link remains the T2
differential/exhaustive artifacts (`proof/wer08_parse.json`,
`proof/wer16_pdf.json`, `proof/wer19_billing.json`, `proof/wer24_cycle.json`)
and the dependency assumptions in `PROOF_HOLES.md`. WER-08 is integer-level
(no string theory); WER-16 is the structural xref/prefix-sum core only and
byte-level validation through `pkg/pdf` remains the T2/T4 oracle; WER-24's
saturating-literal behaviour is covered by the non-negativity and
`Cycle.new`-guard claims rather than a full `i64` bitvector model.

## 9. Lane D1 addition: WER-28 audit anchor

Lane D1 adds one SMT-LIB2 file (10 obligations), all `unsat` under Z3
`5.5.0 - 64 bit`; `proof/smt/results_D1.json` records the per-file count and
`sh proof/smt/run.sh` reports `files=40 checks=269 failed=0`.

| INV | file | checks | statement |
|---|---|---:|---|
| WER-28 | `proof/smt/wer28_anchor.smt2` | 10 | Unbounded-integer model of `weregild/anchor.blood`: `Verify(anchor, log, key)` iff the key is non-empty, `log.verify()` holds, `a_head = root`, `a_size = size`, and `a_mac = M(key, root, size)`, where `M` is encoded as the injective datatype constructor `mac(key, root, size)`. Proved: reflexivity (same log and key verifies); a different key fails; a rolled-back log (smaller size) fails; an extended log with a stale anchor size fails; an extended log with updated head/size but the old mac fails; a rewritten log (same size, different root) fails; a tampered mac fails unless it equals the recomputed value (and that value is the only accepted changed mac); an empty key and an invalid log both fail. |

### 9.1 Model-to-source refinement and caveats

The SMT `Verify` predicate is a manual abstraction of `anchor_compute` plus
`Anchor.matches` in `weregild/anchor.blood`; the link back to the kernel is
the T2 anchor tests (`weregild/anchor_tests.blood`,
`weregild.store/store_anchor_tests.blood`). The mac is modeled as an injective
constructor, so the proof is conditional on **H-02**: SHA-256 collision
resistance and the domain-separated keyed digest construction remain
dependency assumptions in `PROOF_HOLES.md`. This is a model proof of the
verification rule, not a proof of SHA-256 itself; no collisions between
different `(key, root, size)` triples are assumed possible. Same
unbounded-Z/no-overflow caveat as §5 (`size` is a `u64` in the implementation).

## 10. Lane F1 addition: WER-38 fee settlement and refund bounds

| INV | file | checks | statement |
|---|---|---:|---|
| WER-38 | `proof/smt/wer38_settle_bound.smt2` | 5 | Unbounded-integer model of the settlement core in `weregild/reconcile.blood`: a payment `p > 0` carries a rounded fee `f` with `0 ≤ f < p`, the net `n = p − f` is applied to an invoice of gross `g ≥ 0` as `paid' = min(g, n)`, and a refund `r` with `0 < r ≤ paid'` lowers `paid'' = paid' − r`. Proved: a settled balance stays inside `[0, gross]` with `paid' + outstanding' = gross`; the applied amount never exceeds the gross nor the net; a second payment on the same invoice keeps `paid` inside `[0, gross]` (the same-invoice bound of WER-34, which models one invoice; the multi-invoice cascade loop is covered by the WER-34 tests); a refund of at most the paid amount never goes negative and re-opens `outstanding` by exactly `r`; and refunding more than was paid leaves the accepted domain (so the `r ≤ paid` guard of WER-36 is load-bearing). |

`sh proof/smt/run.sh` now reports `files=29 checks=216 failed=0` under Z3
`5.5.0 - 64 bit`. The model abstracts the decimal fee computation of
`settle_with_fee` into an integer `f` with `0 ≤ f < p` — the rounding mode is
covered by the WER-38 unit tests, not by this file — and assumes unbounded
integers (`i64` minor units are bounded in the implementation, same caveat as
§5).

## 11. Lane F2 addition: WER-34 three-invoice cascade bound

| INV | file | checks | statement |
|---|---|---:|---|
| WER-34 | `proof/smt/wer34_cascade_bound.smt2` | 6 | Unbounded-integer model of the greedy cascade in `weregild/reconcile.blood`: one payment `p ≥ 0` applied in invoice order over grosses `g1, g2, g3` as `a1 = min(g1, p)`, `r1 = p − a1`, `a2 = min(g2, r1)`, `r2 = r1 − a2`, `a3 = min(g3, r2)`, `r3 = r2 − a3`. Proved: every applied amount stays inside its own gross; applied plus unapplied equals the payment (no money created); total applied never exceeds the payment; the unapplied remainder is exactly `p − min(p, g1 + g2 + g3)`; each outstanding balance is gross minus paid, is non-negative and the outstanding total equals total gross minus total applied; and two successive payments on one invoice keep the settled amount inside the gross without losing the first payment. |

`sh proof/smt/run.sh` now reports `files=30 checks=222 failed=0` under Z3
`5.5.0 - 64 bit`. The model is fixed at three invoices in the cascade order the
implementation walks, and assumes unbounded integers (the same `i64` caveat as
§5); the reference-first pass and the `Draft`/`Paid`/`Void` filter are covered
by the WER-34 tests, not by this file.

## 12. Wave 76: WER-07 allocation extended to n = 5..9

The fixed-size WER-07 allocation proof now covers n = 2..9 (previously 2..4).
The WER-07 files share one encoding: signed total `A ∈ Z`, symbolic non-negative
weights with `W = Σ w_i > 0`, 4 obligations each (`L ∈ [0,n)`, `Σ s_i = A`,
floor/ceil for `A ≥ 0`, selected outranks unselected).

Two logically equivalent rewrites make the larger n decidable (`wer07_allocate_n5..n9.smt2`):

- A linear rank key `K_i = n·r_i + (n−1−i)`, so `K_i > K_j` iff `r_i > r_j` or
  (`r_i = r_j` and `i < j`). This replaces the nested `or`/`and` remainder comparisons.
- The asserted equality `W·L = Σ r_i`, which is entailed by the existing division
  constraints (`W·mag = Σ p_i = W·Σ q_i + Σ r_i`); it adds no models and gives z3 the
  multiplication-free form of the leftover identity.

For n = 2..4 the original files (explicit remainder comparisons, no extra equality) are
left unchanged; n = 5..9 use the rank key. n = 9 still decides under the default 1500 s
per-file timeout; n ≥ 10 is not encoded, so an arbitrary-n (parametric) proof remains
open (see `docs/LIMITS.md` §16). Wall times were measured on a shared host and are not a
performance claim: n = 5 ≈ 4–10 s, n = 6 ≈ 4 s, n = 8 ≈ 41 s, n = 9 ≈ 118 s on Z3 5.5.0.
`sh proof/smt/run.sh` reports `files=37 checks=252 failed=0`.

## 13. Wave 81 lane B addition: WER-40 ageing bucket conservation

| INV | file | checks | statement |
|---|---|---:|---|
| WER-40 | `proof/smt/wer40_aging_bound.smt2` | 6 | Unbounded-integer model of `aging` in `weregild/aging.blood`: three symbolic items with `g_i >= 0`, `0 <= p_i <= g_i` and outstanding `o_i = g_i - p_i`; per-item bucket indicators `b_i0..b_i4` in `{0,1}` summing to 1 and contributions `c_ij` equal to `o_i` when `b_ij = 1` and 0 otherwise; bucket totals `t_j = sum_i c_ij` and `total_minor = sum_i o_i`. Proved: the five bucket totals sum to `total_minor`; for a symbolic bucket index `k` in `0..4`, `t_k` equals the sum of the outstandings of the items assigned to `k`; each item's outstanding is non-negative; the threshold function `bucket(d)` (0 for `d <= 0`, 1 for 1..30, 2 for 31..60, 3 for 61..90, 4 for `d >= 91`) is total on the integers and its five ranges are disjoint and cover `Z`; an item in the 90+ bucket has `d >= 91` and conversely `d >= 91` lands in 90+; and each item's five contributions are non-negative and sum to its outstanding (no loss or duplication). |
| WER-41 | `proof/smt/wer41_ubl_import.smt2` | 6 | The UBL importer's two maps round-trip: `unescape` of each entity `escape_xml` emits is the original character, the entities are distinct, an ordinary character passes both maps unchanged, no escaped metacharacter leaves a raw `<` or `>`; and the VAT percent text round trip over `0 ≤ bps ≤ 100000000` (plus a one-digit fraction padded to hundredths). |

`sh proof/smt/run.sh` reports `files=37 checks=252 failed=0` under Z3
`5.5.0 - 64 bit`. The model fixes the item count at three and abstracts the date
parsing into an integer day count `d`; the calendar-date validation and
`days_past_due` civil-day arithmetic are covered by the WER-40 tests, and the
proof assumes unbounded integers (same `i64` caveat as §5).

## 14. Wave 82 lane B addition: WER-38 fee bounds

| INV | file | checks | statement |
|---|---|---:|---|
| WER-38 | `proof/smt/wer38_fee_bound.smt2` | 6 | Unbounded-integer model of the fee computation in `reconcile.settle_with_fee`: for a payment `A >= 1` and an accepted rate `0 <= bps <= 10000`, the fee `F = round(bps/10000 * A)` is encoded as the Euclidean quotient of `bps*A + d` by `10000` with a rounding adjustment `0 <= d < 10000` (`bps*A + d = 10000*F + R`, `0 <= R < 10000`), which covers half-even, half-up and down in one bound. Proved: `0 <= F <= A`; `(A - F) + F = A`; the net is non-negative and the caller's `net > 0` guard is exactly `F < A`; a rate above `10000` bps always has `F >= A`, so the `net > 0` guard fails and no valid call has `bps > 10000`; a zero rate leaves the payment untouched (`F = 0`, net `= A`); and for `bps1 <= bps2` with the same rounding adjustment `d`, `F1 <= F2` (monotone rate). |

`sh proof/smt/run.sh` reports `files=39 checks=263 failed=0` under Z3 `5.5.0 - 64 bit`.
Each obligation's preconditions plus body were checked satisfiable in a temporary copy
(6 `sat`, removed, not committed), so the `unsat` answers are not vacuous. Because
`bps*A` is a symbolic product the file uses `(set-logic QF_NIA)`; the model abstracts
the decimal fee computation into an integer `F` and assumes unbounded integers (same
`i64` caveat as §5). The rounding-mode equality and `std.Malformed` paths are covered by
the WER-38 unit tests (`weregild/fee_tests.blood`).

## 15. Wave 83 lane B addition: WER-37 converted settlement cascade

| INV | file | checks | statement |
|---|---|---:|---|
| WER-37 | `proof/smt/wer37_converted_cascade.smt2` | 5 | Unbounded-integer model of `reconcile.settle_converted` feeding the `settle_core` cascade of `weregild/reconcile.blood`: two symbolic invoices with grosses `g1, g2 >= 0`, two converted payments `p, q >= 0` (conversion is one WER-14 rounding, proved in `wer14_fx_identity_bounds.smt2`; the converted integer is the input here), and a symbolic reference order `r1, r2 in {0,1,2}` (invoice 1, invoice 2, or none) with the `remaining > 0` guards of the implementation. Proved: total applied never exceeds `p + q`; each invoice stays inside `[0, gross]` after the cascade; the leftover equals `sum(P) - sum(paid_i)` and is non-negative; a payment converted to zero or below credits no invoice from any in-range settled state; and `sum(paid_i) + leftover = sum(P)` with the leftover equal to the converted money above the total gross (no rounding residue, independent of the reference order). |

`sh proof/smt/run.sh` reports `files=39 checks=263 failed=0` under Z3
`5.5.0 - 64 bit`. Each obligation's preconditions plus body were checked satisfiable
in a temporary copy (5 `sat`, removed, not committed), so the `unsat` answers are not
vacuous. The model fixes the count at two invoices and two payments and abstracts the
conversion into the converted integer `P`, which is validated and refused if `<= 0`
by `settle_converted`; the currency table lookup and the seven rounding modes are
covered by the WER-37 tests and the WER-14 SMT file, and the proof assumes unbounded
integers (same `i64` caveat as §5).

## 16. Wave 89 lane B addition: WER-38 fee split rule

| INV | file | checks | statement |
|---|---|---:|---|
| WER-38 | `proof/smt/wer38_fee_split.smt2` | 6 | Unbounded-integer model of the fee split in `reconcile.settle_fees` (`weregild/reconcile.blood`): a fee `F >= 0` is split across the three settlements it was applied to, in application order, over the applied net amounts `a1, a2, a3 >= 0` with `A = a1 + a2 + a3`, by the penny-exact rule `F * a_i = A * q_i + r_i` with `0 <= r_i < A` (the Euclidean form of `share_i = floor(F * a_i / A)`), and the leftover `L = F - (q1 + q2 + q3)` is handed one minor unit each to the first `L` settlements. Proved when `A > 0`: the shares never exceed the fee (`q1 + q2 + q3 <= F` and each `q_i <= F`) and `L >= 0`; the leftover rule closes the sum exactly (`0 <= L < 3`, `A * L = r1 + r2 + r3`, so `e_i = 1` iff `L >= i` gives `e_i in {0,1}`, `sum e_i = L` and `sum(q_i + e_i) = F`); every share is non-negative and an applied amount of zero gets a zero share; any model of the rule has `A > 0` (at `A = 0` the remainder bound `0 <= r_i < A` has no solution, so the `applied_total > 0` guard is required and an unapplied payment records nothing); and the single-minor case `F = 1` on a split payment gives `q1 = q2 = q3 = 0`, `L = 1` and closed shares `(1, 0, 0)` (and `q1 = 1`, `L = 0` when one settlement takes the whole `A`). |

`sh proof/smt/run.sh` reports `files=40 checks=269 failed=0` under Z3 `5.5.0 - 64 bit`.
Each obligation's preconditions plus body were checked satisfiable in a temporary copy
(6 `sat`, removed, not committed), so the `unsat` answers are not vacuous. The rule's
equation `F * a_i = A * q_i + r_i` is bilinear, so the file uses `(set-logic QF_NIA)`
like `wer38_fee_bound.smt2`; the model fixes the count at three settlements, abstracts
the decimal floor split into the integer Euclidean quotient, and assumes unbounded
integers (same `i64` caveat as §5). Which settlements a payment touches, the decimal
`div_rounded(..., .Floor)` path and the `FeeRecord` emission are covered by the WER-38
unit tests (`weregild/fee_record_tests.blood`).
