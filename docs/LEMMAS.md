# weregild — algebraic lemmas (T3 candidates)

Status snapshot: 2026-12-28, Blood `0.0.25`. This document discharges the algebraic core of
five weregild invariants on paper: WER-01, WER-05, WER-06, WER-07 and WER-12.
It also records whether each lemma is machine-checked and why the current tier in
`inv.toml` stays at **T2** until a kernel exists.

**Machine-checked status of every lemma in this file: no.** All five are complete
pen-and-paper proofs against the stated assumptions. Blood `0.0.25` ships no proof kernel,
no dependent-type checker and no arithmetic decision procedure; `pkg/verify` is a
finite-state model-checker and bounded-trial harness, not a kernel (assessment in
§1.2). Existing T2 artifacts under `proof/` remain the machine-checked evidence.
The per-lemma metadata mirror lives in `proof/lemmas/index.json`.

## 1. Scope and machine-checking status

| Lemma | INV | Current tier | Target tier | Machine-checked | Primary machine evidence |
|---|---|---|---|---|---|
| L1 allocation conservation | WER-07 | T2 | T3 | no (paper proof) | `proof/wer07_allocate.json` |
| L2 single-rounding monotonicity and ties | WER-06 | T2 | T3 | no (paper proof) | `proof/wer06_rounding.json` |
| L3 proration bounds | WER-12 | T2 | T3 | no (paper proof) | `proof/wer12_proration.json` |
| L4 hash-chain append-only tamper evidence | WER-05 | T2 | T3 | no (paper proof) | `proof/wer05_audit_chain.json` |
| L5 invoice conservation (sum decomposition) | WER-01 | T2 | T3 | no (paper proof) | `proof/wer01_conservation.json` |

### 1.1 Conventions used throughout

For a currency marker `C` with `mu = C.minor_units()` (`EUR` 2, `JPY` 0, `KWD` 3), a
`Money<C>` value is represented by an integer `A ∈ Z` of minor units, stored as the exact
decimal `A · 10^(−mu)` (WER-18, `weregild/money.blood`). Every theorem below is stated on
those integers; the decimal layer is used only for exact representation. `fails std.Overflow`
means an operation stops instead of wrapping or saturating (WER-09), so each conservation or
bounds statement is conditional on successful return unless stated otherwise.

The dependency assumptions used are the IDs of `PROOF_HOLES.md`:

- **H-01** `pkg/decimal`: 96-bit base-10 arithmetic is exact with the documented rounding
  modes (`Decimal.checked_add/checked_sub/checked_mul`, `mul_rounded`, `div_rounded`,
  `Decimal.allocate`).
- **H-02** `pkg/merkle`: SHA-256 is collision resistant and RFC 6962 domain separation
  (`hash_leaf` / `hash_node`) holds.
- **H-06** `std.crypto` pre-alpha: SHA-256 implementation correctness, inherited from H-02.
- **H-07** `minor_units ≤ 28` for currency markers, so the decimal scale is representable.
- **H-10** pinned toolchain `0.0.25` behaves as the checked artifacts.

### 1.2 `pkg/verify` assessment (requested check)

`pkg/verify` is usable in a pure package (`caps: []`, no `needs` on the APIs below) as a
`Dep { name: "verify", source: .Blood }`, and it works inside tests. Its API was read from
`std.sig`/`pkg.sig` (Blood 0.0.25) and probed in a scratch package outside this workspace
(no repository file was changed for the probe):

- `verify.Proof<A>` has five variants: `Proved { stats }`, `Bounded { states, edges, depth,
  reason }`, `Sampled { accepted, rejected, masked }`, `Violated { .. }`, `Unknown { .. }`.
- `verify.check` / `verify.property` / `verify.check_compare` run a fixed number of random
  trials and return `Proof.Sampled` (probe: 16 trials, `assert_proved` fails; the variant
  was `Sampled` with `accepted == 16`).
- `verify.Spec.try_explore` exhaustively explores a **finite** state graph defined by a
  `verify.Model` (`init`, `actions`, `step`, `check`). It returns `Proof.Proved` only when
  the reachable graph is exhausted within `max_states`/`max_depth` (probe: a 9-state counter
  model returns `Proved`); otherwise it returns `Proof.Bounded`.
- `verify.Property`/`Temporal` run liveness checks over such a finite graph; `Spec.conform`
  and `Spec.refine` compare a `Sut` against a finite model; `breaks` is mutation testing.

There is **no** proof-term language, no induction principle, no symbolic integer/bitvector
solver, and no lemma-to-kernel checker in Blood `0.0.25`. Consequently `pkg/verify` can
strengthen T2 (more exhaustive finite models, deterministic bounded trials, mutation gates)
but cannot discharge an unbounded statement over `Z` or a SHA-256 collision-resistance
reduction. No machine-checked lemma file was therefore written under `proof/`; the honest
status is prose proof, with the existing T2 artifacts kept as the machine-checked residue.
Details of the probe are in `proof/lemmas/verify-assessment.md`.

## 2. Lemma L1 — WER-07 allocation conservation

**Statement.** Let `A ∈ Z` be a `Money<C>` total in minor units, `n ≥ 1`, and
`w_0, …, w_(n−1) ∈ N` weights with `W = Σ w_i > 0` and `W` representable without overflow.
`Money.allocate(A, w)` returns `n` shares whose minor-unit integers `s_i` satisfy

```
Σ_{i=0}^{n-1} s_i = A
```

even when `A < 0`; the shares are `s_i = q_i + ε_i` with `q_i = floor(|A| w_i / W)`, a
subset of `|A| − Σ q_i` indices incremented by one (largest remainders, ties to the lower
index).

**Source alignment.** `Money.allocate` (`weregild/money.blood:196-205`) delegates to
`decimal.Decimal.allocate(a.amount, weights, mu)`, which computes the same integer shares at
scale `mu` (H-01). The T2 model `weregild.model.ref_allocate` implements the magnitude +
largest-remainder procedure and was differentially checked against it
(`proof/wer07_allocate.json`, 15352 allocations, 88881 checks). The combinatorial core
below is independent of the decimal library.

**Assumptions / holes:** H-01 (exact `Decimal.allocate`), H-07, H-10. Empty weights,
all-zero weights and weight-sum overflow fail `std.Malformed`/`std.Overflow` before the
identity is claimed.

**Proof.**

1. Let `m = |A| ∈ N`. For each `i`, divide `m·w_i` by `W`:
   `m·w_i = W·q_i + r_i` with `0 ≤ r_i ≤ W − 1`, where `q_i = floor(m·w_i / W)`.
2. Sum the `n` divisions. Since `Σ w_i = W`,
   `W·m = m·W = Σ m·w_i = W·Σ q_i + Σ r_i`.
   Hence `Σ r_i = W·(m − Σ q_i)`. The left side is a multiple of `W`, so
   `L := m − Σ q_i = (Σ r_i) / W` is a non-negative integer.
3. Bound `L`: `0 ≤ Σ r_i ≤ n·(W − 1) < n·W`; dividing by `W` gives
   `0 ≤ L ≤ n − 1 < n`.
4. The distribution loop performs exactly `L` iterations. Each iteration chooses an index
   whose `used` flag is still 0; since `L < n`, an unused index always exists. It sets
   `used[best] = 1` and adds 1 to that share. Thus final shares are `s_i = q_i + ε_i` with
   `ε_i ∈ {0, 1}` and `Σ ε_i = L`.
5. Therefore `Σ s_i = Σ q_i + Σ ε_i = Σ q_i + L = m = |A|`.
6. For `A ≥ 0` the result is `m = A`; for `A < 0` every share is negated
   (`s_i ↦ −s_i`), so the sum is `−m = A`. In both cases the minor-unit sum equals `A`.
7. The tie-break (`is .Greater` only replaces the current best, so an equal remainder
   keeps the lower index) selects *which* `ε_i` are 1; it has no effect on `Σ ε_i = L`,
   hence no effect on conservation.
8. Because every `q_i` and `ε_i` is an integer at scale `mu`, summing the returned decimal
   values is exact integer addition (H-01), so the sum of the returned `Money` values is
   exactly the original amount in `C`.

**Machine-checked:** no. T2 artifact: `proof/wer07_allocate.json` (bounded exhaustive
differential, 15352 allocations / 88881 checks, 0 failures).

## 3. Lemma L2 — WER-06 single-rounding monotonicity and tie rules

**Statement.** For each of the seven `decimal.Rounding` modes `R` (`HalfEven`,
`HalfAwayFromZero`, `HalfTowardZero`, `TowardZero`, `AwayFromZero`, `Ceiling`, `Floor`):

1. `R: R → Z` is a well-defined non-decreasing function.
2. `R(k) = k` for every integer `k`.
3. For an amount `A` (minor units) and decimal quantity `q = m·10^(−s)` with integer
   mantissa `m` and scale `s`, `Money.mul(a, q, R)` returns minor units
   `R(A·m / 10^s)` (and `Money.div(a, m·10^(−s), R)` returns `R(A·10^s / m)` when `m ≠ 0`)
   computed with exactly one rounding, without an intermediate rounding of the product.
4. When `A·m / 10^s` (respectively `A·10^s / m`) has fractional part exactly `1/2`, the
   outcome is exact for every mode: `HalfEven` chooses the even neighbour,
   `HalfAwayFromZero` chooses the neighbour with larger absolute value,
   `HalfTowardZero` chooses the neighbour toward zero; the directed modes ignore the tie
   and apply their own direction. A tie is detected by the exact integer comparison
   `2·remainder` against the divisor, never by approximate arithmetic.
5. `Money.parse` is exact: `Decimal.parse_exact` followed by `rescale_exact(mu)` fails
   `decimal.Inexact` on any digit beyond the minor unit, so no silent rounding occurs.

**Source alignment.** `Money.mul`/`Money.div` (`weregild/money.blood:178-193`) call
`decimal.Decimal.mul_rounded(quantity, mu, rounding)` / `div_rounded(divisor, mu, rounding)`
once. The reference model `weregild.model.ref_div_round`, `ref_money_mul`,
`ref_money_div` implements the same integer quotient/remainder rule; T2 differential
`proof/wer06_rounding.json` covered 131805 checks over all seven modes.

**Assumptions / holes:** H-01 (decimal mantissa arithmetic and the documented rounding
modes), H-10. Overflow is declared (`fails std.Overflow`), so the statement is conditional
on successful return.

**Proof.**

1. *Definition of the rounding functions.* Write any real `x = k + f` with `k = floor(x)`
   and `f ∈ [0, 1)`. Every one of the seven modes has the form
   `R(x) = k + δ(x)` with `δ ∈ {0, 1}`:
   - `Floor`: `δ = 0`.
   - `Ceiling`: `δ = 0` if `f = 0`, else `1`.
   - `TowardZero`: for `x ≥ 0`, `δ = 0` (floor); for `x < 0`, `δ = 0` if `f = 0` else `1`
     (truncation to `ceil(x)`).
   - `AwayFromZero`: for `x ≥ 0`, `δ = 0` if `f = 0` else `1`; for `x < 0`, `δ = 0`.
   - `Half*`: `δ = 0` for `f < 1/2`, `δ = 1` for `f > 1/2`; at `f = 1/2`, `δ` is fixed
     by the mode: `HalfEven` chooses the even neighbour (if `k` is even, `δ = 0`; else
     `δ = 1`), `HalfAwayFromZero` chooses `δ = 1` for `x > 0` and `δ = 0` for `x < 0`,
     `HalfTowardZero` the reverse. In both cases the real value is rounded to the
     only integer with that rule.
2. *Well-definedness and integer fixed points.* At an integer `x = k` we have `f = 0` and
   `δ = 0` for all seven modes (the `Half*` modes have no fractional part, and directed
   modes do not move an exact integer). Hence `R(k) = k`. Every real has a unique floor
   and the decision above is determined, so `R` is a function.
3. *Monotonicity.* Let `x ≤ y`, with `x = k_x + f_x`, `y = k_y + f_y`.
   - If `k_x = k_y = k`, then `f_x ≤ f_y`. All seven `δ` functions are non-decreasing in
     `f` on `[0, 1)` (constant, step at `f = 0`, step at `f = 1/2`, or constant `0`/`1`;
     the value at `f = 1/2` lies between the one-sided limits, so the three `Half*`
     choices are non-decreasing). Hence `R(x) ≤ R(y)`.
   - If `k_x < k_y`, then `k_y ≥ k_x + 1`, so
     `R(x) ≤ k_x + 1 ≤ k_y ≤ R(y)`.
   Thus every mode is non-decreasing.
4. *Single rounding of `Money.mul` / `Money.div`.* A `Money` amount at scale `mu` is
   `A·10^(−mu)` with `A ∈ Z`; a decimal quantity is `m·10^(−s)`. Their exact product is
   `A·m·10^(−(mu+s))`. Converting the product into minor units gives
   `A·m·10^(−s)`, a rational whose numerator `A·m` is the exact integer product of the
   mantissas (H-01) and whose denominator is `10^s`. `mul_rounded` computes the integer
   quotient of `A·m` by `10^s` and applies one rounding via the exact remainder comparison;
   it never rounds an intermediate value (there is no intermediate scale). Therefore the
   output is `R(A·m / 10^s)` and the only rounding is the final one. `Money.div` is the
   symmetric case: the exact quotient of minor units is `A·10^s / m` (division by zero
   fails `std.DivByZero`), and `div_rounded` rounds once at scale `mu`.
5. *Exact tie handling.* Write the integer division of the numerator magnitude by the
   denominator magnitude as `|N| = d·q_0 + r` with `0 ≤ r < d`. The fractional part is
   `r/d`; it is exactly `1/2` iff `2r = d`, an integer equality. The implementation
   compares `2r` with `d` (`ref_div_round` and the decimal API); this is exact because
   all operands are integers. For `2r = d`, the parity test `q_0 mod 2` implements
   `HalfEven`; sign-aware increment implements `HalfAwayFromZero`/`HalfTowardZero`.
   Directed modes are determined by `r ≠ 0` and the sign of the quotient, not by
   approximation. Thus no half-case is lost or rounded twice.
6. *Parse exactness.* `Money.parse` calls `Decimal.parse_exact` and `rescale_exact(mu)`.
   `parse_exact` preserves all input digits exactly; `rescale_exact` fails
   `decimal.Inexact` if any nonzero digit would be dropped below scale `mu`. Hence the
   returned value equals the input and no rounding is performed.

**Corollaries.** For fixed `q ≥ 0`, `A ↦ Money.mul(a, q, R)` is monotone in `A` because
`x ↦ A·q` is monotone and `R` is monotone. For fixed `c > 0` the same holds for `Money.div`.
`Money.mul(a, 1, R) = a` and `Money.div(a, 1, R) = a`, matching the T1 `ensures` clauses.

**Machine-checked:** no (T2 artifact: `proof/wer06_rounding.json`, 131805 checks across
7 rounding modes, 0 failures).

## 4. Lemma L3 — WER-12 proration bounds

**Statement.** Let `A ∈ Z` be `amount` in minor units with `A ≥ 0`, and let
`k = kept_days`, `t = total_days` with `0 ≤ k ≤ t` and `t > 0`. If
`prorate(amount, k, t, R)` returns successfully, its minor-unit value `P` satisfies

```
0 ≤ P ≤ A,        P = round_R(A·k / t),        k = t  ⇒  P = A,
```

and `P` is monotone non-decreasing in `k`. For `k < 0` or `t < 0` the function fails
`std.Malformed`; for `t = 0` it fails `std.DivByZero`.

**Source alignment.** `weregild/proration.blood:19-25` first calls
`Money.scale_by(amount, kept_days)` (exact integer multiplication, checked) and then
`Money.div(..., Decimal.from_i64(total_days), rounding)` (one rounding at scale `mu`).
By L2 this returns `round_R(A·k / t)`. The reference model `ref_prorate` and the
`ensures` clause on `prorate` (`weregild/proration.blood:20`) state the same bounds;
`proof/wer12_proration.json` records 52776 T2 checks.

**Assumptions / holes:** H-01, H-07, H-10. `Money.scale_by` and `Money.div` may fail
`std.Overflow`; the bounds hold whenever the call returns.

**Proof.**

1. The exact rational value before rounding is `x = A·k / t`. Since `A ≥ 0`, `k ≥ 0`
   and `t > 0`, `x ≥ 0`. For every rounding mode `R`, `R(x) ≥ 0` when `x ≥ 0`:
   with `x = q + f`, `q = floor(x) ≥ 0` and `δ ∈ {0, 1}` (L2 step 1), so `R(x) ≥ 0`.
2. Since `0 ≤ k ≤ t` and `A ≥ 0`, `A·k ≤ A·t`, hence `x ≤ A`. By monotonicity of `R`
   (L2 step 3), `R(x) ≤ R(A)`. Since `A` is an integer, `R(A) = A` (L2 step 2), giving
   `P ≤ A`.
3. If `k = t`, then `x = A·t / t = A` exactly (no remainder), so `R(A) = A` for every
   mode. The identity is exact, not merely up to rounding.
4. If `k_1 ≤ k_2`, then `A·k_1 / t ≤ A·k_2 / t` (multiplying by non-negative `A/t`),
   and monotonicity of `R` gives monotonicity of `P` in `k`.
5. The guards reject negative days (`std.Malformed`) and a zero period (`std.DivByZero`)
   before the division, so no trap or undefined division reaches the identity.

**Machine-checked:** no (T2 artifact: `proof/wer12_proration.json`, 52776 checks,
0 failures; T1 contract in `weregild/proration.blood:20`).

## 5. Lemma L4 — WER-05 hash-chain append-only tamper evidence

**Statement.** Model SHA-256 by a function `H: {0,1}* → {0,1}^256` (assumed collision
resistant, H-02/H-06). Domain-separated `pkg/merkle` encodings are
`H_leaf(x) = H(0x00 || x)` and `H_node(a,b) = H(0x01 || a || b)`. For a sequence of
payloads `P = [p_0, …, p_(n−1)]` define the canonical chain `C(P)` recursively:
`h_(−1) = 0^256`;
`ph_i = H_leaf(p_i)`;
`h_i = link(h_(i−1), ph_i, i)` where
`link(prev, ph, s) = H_node(H_node(prev, ph), H_leaf(LE64(s)))`;
`entry_i = (seq = i, prev = h_(i−1), hash = h_i, payload_hash = ph_i)`.

Then:

**(a) Acceptance implies canonical chain.** If `verify_chain(E, P)` returns true for an
entry array `E = [e_0, …, e_(n−1)]` and payload array `P` of equal length, then
`e_i = entry_i` for all `i`, i.e. `E = C(P)`.

**(b) API append-only.** Every reachable `AuditLog` state equals `C(P)` for the recorded
payloads `P`; only `append` can modify the log, it adds one entry at the end, and it never
changes an existing entry.

**(c) Tamper evidence.** Fix an honest chain `C(P)` and an anchored digest
(`len`, chain head `h_(n−1)`, or Merkle root over entry hashes). If an adversary produces
an accepted `(E', P')` whose content differs from `(C(P), P)` in any position other than a
suffix truncation, then either the anchored digest differs (detection), or the adversary
has exhibited a collision (equivalently a second preimage) of the domain-separated SHA-256
functions `H_leaf` or `H_node`. Under H-02/H-06 this is computationally infeasible
(collision work ≈ `2^128`, preimage ≈ `2^256`).

**Source alignment.** `weregild/audit.blood`: `seq_digest` (`:27-31`), `link_hash`
(`:33-36`), `append` (`:40-54`), `verify_chain` (`:94-120`); `AuditLog` fields are private
and the public API exposes only `new`, `append`, readers returning clones, `verify`,
`root`, `tree_head`, `proof` and `verify_inclusion`. `proof/wer05_audit_chain.json` records
313 T2 mutations of a 4-entry log (all non-prefix tampering rejected).

**Assumptions / holes:** H-02 (SHA-256 collision resistance and RFC 6962 domain
separation), H-06 (SHA-256 implementation), H-10. The truncation-prefix limitation is
explicit and not hidden by the assumption.

**Proof.**

1. **Part (a), induction on `i`.** The verifier checks, for every `i`:
   (i) `e_i.seq = i`; (ii) `e_i.prev = prev` where `prev` starts at `0^256` and is set to
   `e_(i−1).hash` after each iteration; (iii) `e_i.payload_hash = H_leaf(P[i])`;
   (iv) `e_i.hash = link(e_i.prev, e_i.payload_hash, e_i.seq)`; and lengths agree.
   Base `i = 0`: (i) gives `seq = 0 = h_(−1)` and (ii) gives `prev = 0^256 = h_(−1)`;
   (iii) gives `payload_hash = H_leaf(p_0)`; (iv) gives
   `e_0.hash = link(0^256, H_leaf(p_0), 0) = h_0`. Inductive step: assume
   `e_(i−1) = entry_(i−1)`, so the verifier's `prev` variable equals `h_(i−1)`; then the
   same four checks give `e_i.seq = i`, `e_i.prev = h_(i−1)`,
   `e_i.payload_hash = H_leaf(p_i)`, and
   `e_i.hash = link(h_(i−1), H_leaf(p_i), i) = h_i`. Hence `e_i = entry_i` for all `i`.
2. **Part (b).** `AuditLog` is a struct with private `entries` and `payloads`; there is no
   public deletion, replacement or reorder operation (`entries()`/`payloads()` return
   clones; `entry(i)`/`payload(i)` are read-only). `append` computes
   `seq = entries.len()`, `prev = 0^256` if `seq = 0` else the last `hash`, then pushes
   the new entry and payload. By induction over calls, the stored state is exactly `C(P)`
   for the sequence of appended payloads; old entries are never touched.
3. **Part (c), reduction to collision resistance.** Suppose `(E', P')` is accepted.
   - *First difference at a position.* Let `j` be the least index where the payload
     sequence differs (or `j` is the first structural difference: inserted/deleted entry,
     reorder; identical-length case handled here, differing lengths below). If
     `H_leaf(P'[j]) = H_leaf(P[j])` with `P'[j] ≠ P[j]`, the two distinct payloads give a
     SHA-256 collision on the domain-separated leaf function. Otherwise the leaf digests
     differ and the chain hashes diverge from the first `j` onward, unless a `H_node`
     collision occurs.
   - *Hash equality with changed inputs.* If two chains differ at index `j` but share
     `h_j = h'_j`, then `link(h_(j−1), ph_j, j) = link(h'_(j−1), ph'_j, j)`. Since
     `seq = j` is fixed for a position, equality of the outer `H_node` implies equality of
     its two inputs unless the outer node hash collides: either the inner digests
     `H_node(h_(j−1), ph_j)` and `H_node(h'_(j−1), ph'_j)` are equal for different inputs
     (a collision) or the inner inputs agree. If the inner inputs agree but the inputs to
     the inner `H_node` differ (changed `prev` or `payload_hash`), that is a collision on
     `H_node`; if they agree, then `h_(j−1) = h'_(j−1)` and `ph_j = ph'_j`. Repeating
     backwards to the first difference shows that an accepted chain with a changed payload
     or entry field whose head matches the honest head yields a SHA-256 collision in
     `H_leaf` or `H_node`. If the head does not match the anchored head, detection is
     immediate (`head`/`root` comparison).
   - *Sequence-number or ordering changes.* Changing any `seq` without changing the
     check index fails check (i). Rewriting `seq` together with recomputed hashes means the
     attacker has built the canonical chain for a new payload sequence (Part (a)); either
     the new sequence equals the honest one and the same argument applies, or the head/root
     differs from the anchor and is detected.
   - *Deletions/insertions in the middle.* Removing or inserting at index `k` shifts
     later `seq` values; the original unchanged tail then fails check (i) at `k`. To pass,
     the attacker must recompute all affected `link` hashes for the new sequence; the
     resulting chain is again `C(P')` by Part (a), so it either has a different head/root
     (detected by the anchor) or forces a collision by the first-difference argument.
   - *Suffix truncation.* Dropping the last entries leaves a valid prefix `C(P[0..m])`
     whose `verify_chain` is true and whose own head is internally consistent. This is not
     a collision; it is the standard limitation of append-only logs without an external
     anchor. Detection requires comparing `len`/`head`/`root` with a previously retained
     anchor. Stated honestly and excluded from the tamper claim above.
   - *Changing the payload list without the entries, or vice versa.* `verify_chain`
     recomputes `H_leaf(P[i])` and compares it to `e_i.payload_hash`, and recomputes
     `link`; any mismatch with a valid chain is a collision or a rejection.
4. **Merkle root anchor.** `root()` is the Merkle tree root over the entry hashes under
   the same `H_node` binding (H-02). A changed list of entry hashes with the same root
   yields a Merkle-tree collision; a different root is detected against an anchored root.
   Inclusion proofs verify leaf hashes against the tree head by the same assumption.

**Machine-checked:** no (paper reduction; T2 artifact: `proof/wer05_audit_chain.json`,
313 mutations, 0 failures).

## 6. Lemma L5 — WER-01 invoice conservation (sum decomposition)

**Statement.** Let an invoice have `n ≥ 0` lines `i = 0, …, n−1`. Each line produces a
minor-unit net `net_i ∈ Z` and a minor-unit tax `tax_i ∈ Z` (both at the currency scale
`mu`), and gross `gross_i = net_i + tax_i` (no overflow). Let
`S = Σ net_i`, `T = Σ tax_i`. If `Invoice.totals` returns successfully, then

```
subtotal = S,   tax = T,   total = S + T = Σ gross_i = subtotal + tax
```

exactly in minor units, in the same currency, with no rounding during the summation.

**Source alignment.** `weregild/invoice.blood`:
`LineItem.net` (`:38-40`) and `LineItem.tax` (`:43-47`) return `Money` values at scale
`mu` (their single rounding is inside `Money.mul`; WER-18 keeps the scale);
`LineItem.gross` (`:50-54`) is `Money.add(net, tax)`;
`Invoice.totals` (`:130-145`) starts from `Decimal.ZERO`, accumulates `checked_add` of
each `net.amount()`/`tax.amount()`, converts back with
`Money.from_decimal(..., .HalfEven)` and computes `total = Money.add(subtotal, tax)`.
`proof/wer01_conservation.json` and `proof/wer01_contracts.json` record the T2/T1
artifacts.

**Assumptions / holes:** H-01 (exact decimal addition and rescale), H-07 (`mu` valid),
H-10. All sums are checked; an overflow fails `std.Overflow` rather than wrapping
(WER-09), so the identity is conditional on return.

**Proof.**

1. Each `LineItem.net` is `Money.mul(unit_price, quantity, .HalfEven)` and each
   `LineItem.tax` is `Money.mul(net, vat_rate, .HalfEven)`. By WER-18 and the constructors
   in `weregild/money.blood`, every `Money` amount is stored at scale `mu`; hence
   `net_i` and `tax_i` are integers in minor units, and `gross_i = net_i + tax_i` by
   exact `Money.add` (checked integer addition).
2. In `Invoice.totals`, the accumulator starts at zero. Adding `net_i` (a multiple of
   `10^(−mu)`) to an accumulator that is exactly representable at scale `mu` produces, by
   exact decimal addition (H-01), the exact mathematical sum; any intermediate scale used
   by the decimal library represents the same rational number, and because the sum is a
   multiple of `10^(−mu)` it is exactly representable at `mu`. `checked_add` can only fail
   `std.Overflow`; it never wraps. After the loop,
   `subtotal_d = Σ net_i` and `tax_d = Σ tax_i` exactly.
3. `Money.from_decimal(subtotal_d, cur, .HalfEven)` calls `rescale(mu, .HalfEven)`.
   Since the value is already an exact multiple of `10^(−mu)`, rescaling to scale `mu`
   drops no nonzero digit (the remainder is zero), so the result is the same integer `S`
   with no rounding effect; `.HalfEven` is immaterial. Likewise `tax = T`.
4. `Money.add(subtotal, tax)` is checked exact integer addition, so
   `total = S + T`, and `subtotal + tax = total` holds by definition.
5. By associativity and commutativity of integer addition,
   `Σ gross_i = Σ (net_i + tax_i) = Σ net_i + Σ tax_i = S + T = total`.
   No distributivity between currencies or rounding is involved.
6. The case `n = 0`: the accumulator remains zero, `S = T = 0`, and `total = 0`; the
   identity holds vacuously (and `issue` separately rejects an empty invoice).
7. The proof is independent of the rounding rule inside `net`/`tax`: once each line has
   an integer minor-unit net and tax, the total decomposition is exact. Any rounding
   boundary is covered by L2; conservation itself only needs the exact-sum step.

**Machine-checked:** no (T2 artifact: `proof/wer01_conservation.json`, 1580 checks,
0 failures; T1 contract artifact: `proof/wer01_contracts.json`, 262 checks over 12
clauses).

## 6b. Lemma L6 — WER-29 / WER-30 credit notes (paper + SMT)

Sketched proof, machine-checked in `proof/smt/wer29_credit_bound.smt2` (7 obligations) and
`proof/smt/wer30_credit_numbering.smt2` (9 obligations).

1. `CreditNote.totals` constructs an invoice holding the note lines and calls
   `Invoice.totals`, so L5 (WER-01) applies verbatim: `total = Σ net + Σ tax` with every
   line rounded once. No second rounding path exists.
2. Let `c` be the credited gross for an invoice of gross `G`, `c ≤ G`, and `n` the note
   total. `apply` accepts iff `n > 0` and `c + n ≤ G`, and then sets `c' = c + n`; every
   other case leaves `c` unchanged. By induction on the number of accepted credits `c`
   stays in `[0, G]`; the refused branch is exactly `c + n > G`, so no chain of credits
   can pass the gross and a refusal mutates nothing.
3. `CreditLedger.next_number` increments the counter by one and renders the six-digit
   zero-padded body, so the sequence is strictly increasing, gap-free (consecutive and `b − a`
   apart for `b − a` calls) and injective on the padded range; a refused `apply` never
   calls it.
4. A journal lookup runs before any mutation: a recorded key returns the stored note and
   leaves `c`, the journal length and the counter untouched; a fresh key records exactly
   one entry.

**Machine-checked:** z3 SMT-LIB2, both files `unsat`, 16 obligations, `sh proof/smt/run.sh`.

## 7. Recommended `inv.toml` tier updates

The ratchet in `AGENTS.md` allows tiers to lower only, and defines T3 as "kernel proofs /
algebraic lemmas". Since Blood `0.0.25` has no kernel checker and `pkg/verify` can only
discharge finite-state/bounded models, the honest verdict is:

- **Keep `tier = "T2"`** for WER-01, WER-05, WER-06, WER-07 and WER-12. All five already
  have modelled T2 artifacts with hashes in `inv.toml`; none should be raised on the
  strength of prose alone (silent tier-raising is a gate failure).
- **Keep `target = "T3"`** for those five; they are strong candidates for mechanization
  once a kernel/CIC-lite checker exists.
- Recommended non-breaking registry annotations (if the parent updates `inv.toml`):
  append `"; algebraic proof in docs/LEMMAS.md (paper, unmechanized)"` to `mechanism` and
  add `"docs/LEMMAS.md"` to `extra_artifacts` where an `extra_artifacts` list already
  exists (WER-01, WER-12) or add the field; leave `artifact`, `artifact_hash`, `gate` and
  `status` unchanged so existing gates keep passing.
- Gate mapping remains G0 for WER-06/WER-07, G3 for WER-12, G7 for WER-05, G2 for WER-01.
- The dependency holes H-01 and H-02/H-06 remain the exact proof obligations; a future T3
  kernel run must close or keep them as explicit axioms.

## 8. References

- `SPEC.md` §1, §3, §4, §7; `inv.toml`; `PROOF_HOLES.md` H-01, H-02, H-06, H-07, H-10.
- `weregild/money.blood`, `weregild/invoice.blood`, `weregild/proration.blood`,
  `weregild/audit.blood`, `weregild.model/model.blood`.
- `proof/lemmas/index.json`, `proof/lemmas/verify-assessment.md`.
- Existing T2 artifacts: `proof/wer01_conservation.json`, `proof/wer01_contracts.json`,
  `proof/wer05_audit_chain.json`, `proof/wer06_rounding.json`, `proof/wer07_allocate.json`,
  `proof/wer12_proration.json`, `proof/wer12_contracts.json`.
