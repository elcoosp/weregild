# TLA+ model — Usage aggregation and tier rating

`WER-23` is the usage aggregation and tier rating invariant: `total_between` sums exact
quantities over the half-open window `[from, to)`; graduated tiers price each slice at its own
unit price; and volume mode prices the whole quantity at the unit price of the tier it reaches.
`weregild/usage.blood` implements `UsageLedger.total_between`, `rate` and `sum_lines`, and the
reference model in `weregild.model` gives the bounded differential the SMT and Blood tests
check. This model adds a finite state-machine check with a structurally independent,
load-bearing oracle.

`specs/weregild_usage_tiers.tla` models `weregild/usage.blood`:

- six finite usage events (five on metric `"m"`, one on `"n"`) at timestamps `0..3` with
  quantities `2, 3, 1, 5, 7` on `"m"` (3 and 1 both at timestamp 1, so the ledger carries a
  duplicate timestamp) and `4` on `"n"`;
- `ImplWindowSum(from, to)` filters one metric over `from <= at < to` and sums the exact
  quantities; an event at `from` is counted, one at `to` is not, and both same-timestamp events
  are counted;
- `ImplGraduatedLines(p, q)` slices the quantity per tier, pricing each slice at that tier's
  unit price and keeping the per-tier lines;
- `ImplVolumeLines(p, q)` prices the whole quantity at the first tier whose cap is at least the
  quantity, the unbounded tier, or the last tier beyond every finite cap;
- a non-positive quantity produces no lines and a zero charge.

The finite abstraction scans window `from, to` in `0..4`, four tier tables
(`<<2, -1>>`, `<<3, 6, -1>>`, `<<-1>>`, `<<1, 4, -1>>` with unit prices `<<10, 5>>`,
`<<10, 8, 4>>`, `<<7>>`, `<<20, 15, 9>>`, `-1` the unbounded sentinel) and both modes
`Graduated` and `Volume` (200 states). The duplicate timestamp on `"m"` makes `q = 4` and
`q = 6` reachable, hitting the plan 4 cap 4 and the plan 2 cap 6 exactly.

The independent oracle lives in the marked `ORACLE-BEGIN`/`ORACLE-END` block and calls no
implementation helper, invariant predicate or mutant flag other than `WrongOracle`:
`OSelected`/`OracleSel`/`OracleIndexSum` is a set-recursion sum over the selected event indices
(independent from the forward index fold), `OReachedTier` picks the reached tier as the
minimum of a candidate set rather than a recursive cap scan, `OracleUnitSum` /
`OracleGraduatedTotal` price each unit through `OReachedTier`, `OracleVolumeTotal` prices the
whole quantity through `OReachedTier` and `OracleOk` is the agreement predicate. The
`WrongOracle` flag perturbs the oracle window sum by one so `mutant-oracle-non-identity` proves
the oracle is not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_usage_tiers.tla` | model: finite events, half-open windows, tier tables, graduated/volume rating, marked independent oracle block |
| `specs/weregild_usage_tiers.cfg` | main config: exact sum, boundaries, no double count, graduated slice pricing, volume pricing, independent oracle agreement |
| `specs/weregild_usage_tiers-mutant-double-count-boundary.cfg` | mutant: window includes event at `at = to` — must fail |
| `specs/weregild_usage_tiers-mutant-missing-last-event.cfg` | mutant: last ledger event is dropped — must fail |
| `specs/weregild_usage_tiers-mutant-flat-rate.cfg` | mutant: graduated mode prices everything at the first tier price — must fail |
| `specs/weregild_usage_tiers-mutant-graduated-wrong-tier.cfg` | mutant: graduated slices use the next tier's unit price — must fail |
| `specs/weregild_usage_tiers-mutant-volume-uses-graduated.cfg` | mutant: volume mode prices graduated slices — must fail |
| `specs/weregild_usage_tiers-mutant-graduated-gap.cfg` | mutant: the first finite tier slices one unit short into the next tier; structurally valid, caught only by `OracleAgreement` — must fail |
| `specs/weregild_usage_tiers-mutant-drop-duplicate-timestamp.cfg` | mutant: drops an event whose timestamp matches the previous event; invisible on the previous ledger, which had no same-timestamp event on metric `"m"` — must fail |
| `specs/weregild_usage_tiers-mutant-oracle-non-identity.cfg` | mutant: independent oracle window sum off by one — must fail |
| `tools/tla_usage_tiers.sh` | gate: runs all nine configs, checks expected verdicts (TLC exit 12), self-tests the zero-work, missing-INVARIANT, oracle-independence and oracle-load-bearing guards, and checks docs, proof JSON and the WER-23 mechanism note |
| `proof/tla_usage_tiers.json` | gate record |

## Run

```sh
./tools/tla_usage_tiers.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both lifecycle guards, requires TLC exit 12 on
each invariant violation, and requires `docs/TLA_USAGE_TIERS.md`, `proof/tla_usage_tiers.json`
and the `inv.toml` WER-23 mechanism note citing the model and the gate.

Two oracle self-tests run before the configs:

- **independence**: the gate extracts the `ORACLE-BEGIN`/`ORACLE-END` block, strips comments
  and fails if any implementation predicate, core invariant or mutant flag (other than
  `WrongOracle`) appears in it, or if one of the oracle-owned helpers is missing; it also
  self-tests that check against a leaking oracle;
- **load-bearing**: `mutant-graduated-gap` fails `Inv` (TLC exit 12), and the same mutant
  escapes (TLC exit 0, `No error has been found`) when the marked `OracleAgreement` clause is
  removed from `Inv`.

## Invariants checked (main config)

- `SumExact`: the aggregated quantity equals the independent exact half-open window oracle.
- `NoDoubleCount`: `[from, s) + [s, to) = [from, to)` for every split `s`.
- `BoundaryFromIncluded`: an event at `at = from` is counted in `[from, from + 1)`.
- `BoundaryIncrement`: `[from, t) + quantities at t = [from, t + 1)` for every `t` in the
  window: the event at `to` is excluded from `[from, to)`.
- `EmptyWindowZero`: `to <= from` aggregates to zero.
- `QuantityNonNegative`: aggregated quantity is never negative.
- `GraduatedSlices`: each slice is within its tier bounds, priced at that tier's own unit price,
  ordered by tier, and the slices sum to the quantity.
- `VolumePricing`: volume mode produces one line for the whole quantity, priced at its line's
  tier.
- `TotalIsLineSum`: total is the sum of the priced lines.
- `OracleAgreement`: total equals the independent tier oracle (graduated per-unit or volume
  reached-tier), the load-bearing oracle clause.
- `TypeOk`: finite state domains.

## Results

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_usage_tiers.cfg` | no error | 201 / 200 |
| `weregild_usage_tiers-mutant-double-count-boundary.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_usage_tiers-mutant-missing-last-event.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_usage_tiers-mutant-flat-rate.cfg` | `Inv` violated (expected) | 11 / 11 |
| `weregild_usage_tiers-mutant-graduated-wrong-tier.cfg` | `Inv` violated (expected) | 6 / 6 |
| `weregild_usage_tiers-mutant-volume-uses-graduated.cfg` | `Inv` violated (expected) | 111 / 111 |
| `weregild_usage_tiers-mutant-graduated-gap.cfg` | `Inv` violated (expected) | 6 / 6 |
| `weregild_usage_tiers-mutant-drop-duplicate-timestamp.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_usage_tiers-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 1 / 1 |

Run on 2027-01-02 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of `total_between`,
  `rate` and `sum_lines`; the Blood functions, the full `Vec` event ledger and the decimally
  scaled quantities remain covered by the Blood tests in `weregild.model/model_tests.blood`.
- **Bounded event table and tier grid.** Six events and four tier tables with integer
  quantities; it is a bounded model check, not an unbounded proof over all Decimal inputs.
- **Rounding of `Money.mul` not modelled.** Line amounts are exact integer products; the
  single-rounding of `Money.mul` is covered by `docs/TLA_MONEY_SCALE.md` and the fee model.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
