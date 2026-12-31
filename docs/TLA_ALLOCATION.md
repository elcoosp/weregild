# TLA+ model — largest-remainder allocation

`WER-07` covers `Money.allocate`: given a total in minor units and a vector of non-negative
integer weights, the shares always sum exactly to the total. This model gives the
largest-remainder distribution an explicit finite state-machine check.

`specs/weregild_allocation.tla` models `weregild/model.blood`'s `ref_allocate` (and the
`decimal` allocation it mirrors):

- for a budget `b` and weights `w` with total weight `W > 0`, the exact share of index `i`
  is `b * w[i] / W`; its floor is `(b * w[i]) \div W` and its remainder is `(b * w[i]) % W`;
- `leftover = b - sum(floor[i])` units go one each to the indices with the largest
  remainders, with ties broken toward the earlier index;
- the resulting allocation is a deterministic function of `(b, w)`.

The finite abstraction has three weights in `0..3` (at least one positive), budgets `0..6`,
and the resulting allocation vector. Every reachable state is one `(budget, weights)`
input pair with its allocation, so the model exhaustively checks all 441 input states.

| File | Role |
| --- | --- |
| `specs/weregild_allocation.tla` | model: floor/remainder, tie-breaking selection, the WER-07 invariants |
| `specs/weregild_allocation.cfg` | main config: largest-remainder allocation enabled |
| `specs/weregild_allocation-mutant-round-down.cfg` | mutant: allocate every floor and drop the leftover — must fail |
| `specs/weregild_allocation-mutant-ceil.cfg` | mutant: allocate ceil instead of floor — must fail |
| `specs/weregild_allocation-mutant-lost-remainder.cfg` | mutant: distribute leftover-1 units — must fail |
| `specs/weregild_allocation-mutant-tiebreak-reverse.cfg` | mutant: break remainder ties toward the later index — must fail |
| `specs/weregild_allocation-mutant-extra-first.cfg` | mutant: give the whole leftover to index 1 — must fail |
| `specs/weregild_allocation-mutant-negative.cfg` | mutant: subtract one unit from index 1 — must fail |
| `specs/weregild_allocation-mutant-complement-remainder.cfg` | mutant: rank shares by the complement of their remainder — must fail |
| `tools/tla_allocation.sh` | gate: runs all eight configs, checks expected verdicts, docs, proof JSON and the WER-07 mechanism note |
| `proof/tla_allocation.json` | gate record |

## Run

```sh
./tools/tla_allocation.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work, requires `INVARIANT Inv` in every config, and requires
`docs/TLA_ALLOCATION.md`, `proof/tla_allocation.json` and the `inv.toml` WER-07 mechanism note
citing the model and the gate. It also self-tests that the zero-work and missing-INVARIANT
guards fail.

## Invariants checked (main config)

- `Conservation`: `sum(alloc) = budget`.
- `FloorOrCeil`: every `alloc[i]` equals `floor[i]` or `ceil[i]` of the exact share
  `budget * weight[i] / total_weight`.
- `NoNegative`: every `alloc[i] >= 0`.
- `TieBreakDeterministic`: `alloc` equals an independent canonical largest-remainder
  oracle (its own inline floor/remainder/leftover arithmetic and ranking predicate) with
  remainder ties broken to the earlier index.
- `TypeOk`: state domains and bounds.

## Results (2026-12-31, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_allocation.cfg` | no error | 194482 / 441 |
| `weregild_allocation-mutant-round-down.cfg` | `Inv` violated (expected) | 31 / 31 |
| `weregild_allocation-mutant-ceil.cfg` | `Inv` violated (expected) | 31 / 31 |
| `weregild_allocation-mutant-lost-remainder.cfg` | `Inv` violated (expected) | 31 / 31 |
| `weregild_allocation-mutant-tiebreak-reverse.cfg` | `Inv` violated (expected) | 31 / 31 |
| `weregild_allocation-mutant-extra-first.cfg` | `Inv` violated (expected) | 31 / 31 |
| `weregild_allocation-mutant-negative.cfg` | `Inv` violated in the initial state (expected) | 1 / 1 |
| `weregild_allocation-mutant-complement-remainder.cfg` | `Inv` violated (expected) | 38 / 38 |

Each mutant trips its intended property: round-down, ceil and lost-remainder trip
`Conservation`; tie-break-reverse trips `TieBreakDeterministic`; extra-first trips
`FloorOrCeil` (giving one index more than its ceil when the leftover exceeds one);
negative trips `NoNegative`; complement-remainder trips `TieBreakDeterministic` against the
independent canonical oracle.

No new implementation defect was found; the model confirms WER-07 on this finite domain and
pins seven plausible regressions of the largest-remainder distribution.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of
  `ref_allocate` / allocation; the real decimal path, overflow refusals and signed totals stay
  with the WER-07 differential, SMT proofs and tests (`proof/wer07_allocate.json`).
- **Small domain.** Three weights in `0..3`, budgets `0..6`; this is a bounded exhaustive
  check, not a proof for arbitrary weight vectors or totals.
- **Non-negative budgets only.** Signed totals (allocation computed on the magnitude and
  negated) are covered by the existing differential and tests, not this model.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
