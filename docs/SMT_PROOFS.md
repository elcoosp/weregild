# weregild — SMT machine-checked proofs

Status snapshot: 2026-12-28, Z3 `5.5.0` (64-bit), Blood `0.0.25`.
Machine-readable results: `proof/z3_proofs.json`. SMT-LIB2 sources: `proof/smt/`.
Runner: `sh proof/smt/run.sh`.

This lane adds machine-checked SMT proofs for the arithmetic core of WER-06,
WER-07, WER-11 and WER-12. They are **unbounded integer** proofs (`QF_NIA` over
`Z`), not bitvector proofs and not bounded enumerations; every quantified
statement is proved over all integers in the stated domain (see §4 for the
overflow caveat). All 21 `(check-sat)` obligations answer `unsat`.

## 1. What is proved

| INV | file | checks | statement |
|---|---|---:|---|
| WER-06 | `proof/smt/wer06_rounding_half_even.smt2` | 4 | Half-even rounding is a function; error `\|P − N/D\| ≤ 1/2`; exact ties `2R = D` choose an even neighbour; integer fixed point `N = D·K ⇒ P = K`. |
| WER-06 | `proof/smt/wer06_rounding_monotonic.smt2` | 1 | For `a ≥ 0`, `t > 0`, `0 ≤ k1 ≤ k2`: `round_div(a·k1, t) ≤ round_div(a·k2, t)` in all seven rounding modes. |
| WER-07 | `proof/smt/wer07_allocate_n2.smt2` | 4 | n=2 general largest-remainder allocation: leftover `L ∈ [0,n)`; signed shares sum exactly to the total `A`; for `A ≥ 0` each share is `floor` or `ceil`; selected remainders outrank unselected (ties to lower index). |
| WER-07 | `proof/smt/wer07_allocate_n3.smt2` | 4 | Same for n=3. |
| WER-07 | `proof/smt/wer07_allocate_n4.smt2` | 4 | Same for n=4. |
| WER-11 | `proof/smt/wer11_tax_monotone.smt2` | 2 | `gross = net + round(net·bps/10000)`: `gross ≥ net` for `net ≥ 0, bps ≥ 0`; `gross` is non-decreasing in `net`; every rounding mode. |
| WER-12 | `proof/smt/wer12_proration_bounds.smt2` | 2 | For `amount A ≥ 0`, `total T > 0`, `0 ≤ kept K ≤ T`: `0 ≤ round(A·K/T) ≤ A`; full-period identity `round(A·T/T) = A` (`K = T`); every rounding mode. |

Total: 7 files, 21 obligations, 0 `sat`, 0 `unknown`.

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
unsat wer06_rounding_half_even.smt2 (4 checks)
unsat wer06_rounding_monotonic.smt2 (1 checks)
unsat wer07_allocate_n2.smt2 (4 checks)
unsat wer07_allocate_n3.smt2 (4 checks)
unsat wer07_allocate_n4.smt2 (4 checks)
unsat wer11_tax_monotone.smt2 (2 checks)
unsat wer12_proration_bounds.smt2 (2 checks)
files=7 checks=21 failed=0
```

An individual file can also be checked with
`/opt/homebrew/bin/z3 proof/smt/<file>.smt2`; every printed line must be
`unsat`. `proof/z3_proofs.json` records the same results with the
`Z3 version 5.5.0 - 64 bit` solver string.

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
