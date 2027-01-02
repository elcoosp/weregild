# TLA+ model — largest-remainder allocation

`WER-07` covers `Money.allocate`: given a total in minor units and a vector of non-negative
integer weights, the shares always sum exactly to the total. This model gives the
largest-remainder distribution an explicit finite state-machine check against a structurally
independent oracle.

`specs/weregild_allocation.tla` models `weregild/model.blood`'s `ref_allocate` (and the
`decimal` allocation it mirrors):

- for a budget `b` and weights `w` with total weight `W > 0`, the exact share of index `i`
  is `b * w[i] / W`; its floor is `(b * w[i]) \div W` and its remainder is `(b * w[i]) % W`;
- `leftover = b - sum(floor[i])` units go one each to the indices with the largest
  remainders, with ties broken toward the earlier index;
- the resulting allocation is a deterministic function of `(b, w)`.

The finite abstraction has three weights in `0..4` (at least one positive), budgets `0..6`,
and the resulting allocation vector. Every reachable state is one `(budget, weights)`
input pair with its allocation, so the model exhaustively checks all 868 input states. The
weight range reaches 4 so a weight-clamping defect is observable.

The independent oracle is owned by a marked `ORACLE-BEGIN`/`ORACLE-END` block, which the gate
statically checks for any implementation symbol. `OSumUpTo`, `OTotalW`, `OFloorVec`,
`ORemVec`, `OLeftOver`, `ORanks` and `OracleAlloc` re-derive the largest-remainder allocation
from `(b, w)` with their own recursive sum, own floor/remainder/leftover arithmetic and own
ranking predicate; `OracleOk` compares the state allocation with it. No implementation helper
(`SumRange`, `EffWeight`/`EffVec`, `TotalWeight`, `FloorOf`, `RemainderOf`, `SumFloor`,
`Leftover`, `Outranks`, `SelectSet`, `SelectedCount`, `LargestRemainderAlloc`) is called.
`WrongOracle` adds one unit to index 1 of the oracle's allocation, proving `OracleAgreement`
is not an identity copy. `WeightCap` clamps every implementation weight above 3 to 3: it is
invisible on the previous `0..3` weight domain, still satisfies conservation, floor/ceil
bounds and non-negativity, and is caught only by `OracleAgreement` (the previous model
passed it with no error).

| File | Role |
| --- | --- |
| `specs/weregild_allocation.tla` | model: floor/remainder, tie-breaking selection, independent oracle, the WER-07 invariants |
| `specs/weregild_allocation.cfg` | main config: largest-remainder allocation enabled |
| `specs/weregild_allocation-mutant-round-down.cfg` | mutant: allocate every floor and drop the leftover — must fail |
| `specs/weregild_allocation-mutant-ceil.cfg` | mutant: allocate ceil instead of floor — must fail |
| `specs/weregild_allocation-mutant-lost-remainder.cfg` | mutant: distribute leftover-1 units — must fail |
| `specs/weregild_allocation-mutant-tiebreak-reverse.cfg` | mutant: break remainder ties toward the later index — must fail |
| `specs/weregild_allocation-mutant-extra-first.cfg` | mutant: give the whole leftover to index 1 — must fail |
| `specs/weregild_allocation-mutant-negative.cfg` | mutant: subtract one unit from index 1 — must fail |
| `specs/weregild_allocation-mutant-complement-remainder.cfg` | mutant: rank shares by the complement of their remainder — must fail |
| `specs/weregild_allocation-mutant-weight-cap.cfg` | mutant: clamp every weight above 3 to 3 — must fail only via oracle agreement (missed by the previous `0..3` model) |
| `specs/weregild_allocation-mutant-oracle-non-identity.cfg` | mutant: the independent oracle adds one unit to index 1 — must fail |
| `tools/tla_allocation.sh` | gate: runs all ten configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, checks oracle structural independence and self-tests that `OracleAgreement` is load-bearing, and checks docs, proof JSON and the WER-07 mechanism note |
| `proof/tla_allocation.json` | gate record |

## Run

```sh
./tools/tla_allocation.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). TLC exits 12 on an invariant violation. It fails on zero work, requires
`INVARIANT Inv` in every config, and requires `docs/TLA_ALLOCATION.md`,
`proof/tla_allocation.json` and the `inv.toml` WER-07 mechanism note citing the model and
the gate. It self-tests that the zero-work and missing-INVARIANT guards fail, checks that
the marked oracle block calls no implementation symbol (and rejects a leaking oracle in a
self-test), and self-tests that `OracleAgreement` is load-bearing: the weight-cap mutant
fails with the clause and escapes (exit 0, `No error has been found`) when the clause is
removed from `Inv`.

## Invariants checked (main config)

- `Conservation`: `sum(alloc) = budget`.
- `FloorOrCeil`: every `alloc[i]` equals `floor[i]` or `ceil[i]` of the exact share
  `budget * weight[i] / total_weight`.
- `NoNegative`: every `alloc[i] >= 0`.
- `OracleAgreement`: `alloc` equals the independent oracle allocation, with remainder ties
  broken to the earlier index.
- `TypeOk`: state domains and bounds.

## Results (2027-01-02, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_allocation.cfg` | no error | 753425 / 868 |
| `weregild_allocation-mutant-round-down.cfg` | `Inv` violated (expected) | 38 / 38 |
| `weregild_allocation-mutant-ceil.cfg` | `Inv` violated (expected) | 38 / 38 |
| `weregild_allocation-mutant-lost-remainder.cfg` | `Inv` violated (expected) | 38 / 38 |
| `weregild_allocation-mutant-tiebreak-reverse.cfg` | `Inv` violated (expected) | 38 / 38 |
| `weregild_allocation-mutant-extra-first.cfg` | `Inv` violated (expected) | 38 / 38 |
| `weregild_allocation-mutant-negative.cfg` | `Inv` violated in the initial state (expected) | 1 / 1 |
| `weregild_allocation-mutant-complement-remainder.cfg` | `Inv` violated (expected) | 45 / 45 |
| `weregild_allocation-mutant-weight-cap.cfg` | `Inv` violated (expected; oracle-only) | 60 / 60 |
| `weregild_allocation-mutant-oracle-non-identity.cfg` | `Inv` violated in the initial state (expected) | 1 / 1 |

Each mutant trips its intended property: round-down, ceil and lost-remainder trip
`Conservation`; tiebreak-reverse trips `OracleAgreement` on a remainder tie; extra-first
trips `FloorOrCeil` (giving one index more than its ceil when the leftover exceeds one);
negative trips `NoNegative`; complement-remainder trips `OracleAgreement`; weight-cap trips
only `OracleAgreement`; oracle-non-identity trips `OracleAgreement` in the initial state.

No new implementation defect was found; the model confirms WER-07 on this finite domain and
pins nine plausible regressions of the largest-remainder distribution.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of
  `ref_allocate` / allocation; the real decimal path, overflow refusals and signed totals stay
  with the WER-07 differential, SMT proofs and tests (`proof/wer07_allocate.json`).
- **Small domain.** Three weights in `0..4`, budgets `0..6`; this is a bounded exhaustive
  check, not a proof for arbitrary weight vectors or totals.
- **Non-negative budgets only.** Signed totals (allocation computed on the magnitude and
  negated) are covered by the existing differential and tests, not this model.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
