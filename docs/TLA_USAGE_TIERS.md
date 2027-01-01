# TLA+ model — Usage aggregation and tier rating

`WER-23` is the usage aggregation and tier rating invariant: `total_between` sums exact
quantities over the half-open window `[from, to)`; graduated tiers price each slice at its own
unit price; and volume mode prices the whole quantity at the unit price of the tier it reaches.
`weregild/usage.blood` implements `UsageLedger.total_between`, `rate` and `sum_lines`, and the
reference model in `weregild.model` gives the bounded differential the SMT and Blood tests
check. This model adds a finite state-machine check with an independent oracle.

`specs/weregild_usage_tiers.tla` models `weregild/usage.blood`:

- five finite usage events on metric `"m"` (and one on `"n"`) at timestamps `0..3` with
  quantities `2, 3, 4, 5, 7`;
- `ImplWindowSum(from, to)` filters one metric over `from <= at < to` and sums the exact
  quantities; an event at `from` is counted and one at `to` is not;
- `ImplGraduatedLines(p, q)` slices the quantity per tier, pricing each slice at that tier's
  unit price and keeping the per-tier lines;
- `ImplVolumeLines(p, q)` prices the whole quantity at the first tier whose cap is at least the
  quantity, the unbounded tier, or the last tier beyond every finite cap;
- a non-positive quantity produces no lines and a zero charge.

The finite abstraction scans window `from, to` in `0..4`, four tier tables
(`<<2, -1>>`, `<<3, 6, -1>>`, `<<-1>>`, `<<1, 4, -1>>` with unit prices `<<10, 5>>`,
`<<10, 8, 4>>`, `<<7>>`, `<<20, 15, 9>>`, `-1` the unbounded sentinel) and both modes
`Graduated` and `Volume` (200 states).

The independent oracle never calls the implementation predicates: `OracleIndexSum` is a
set-recursion sum over the selected event indices (independent from the forward index fold),
`OracleTierAtUnit` / `OracleUnitSum` scan the caps once per unit and add the reached unit price
for units `1..quantity`, and `OracleVolumeScan` / `OracleVolumeTotal` find the reached tier and
its whole-quantity charge. The `WrongOracle` flag perturbs the oracle window sum by one so
`mutant-oracle-non-identity` proves the oracle is not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_usage_tiers.tla` | model: finite events, half-open windows, tier tables, graduated/volume rating, independent oracles |
| `specs/weregild_usage_tiers.cfg` | main config: exact sum, boundaries, no double count, graduated slice pricing, volume reached-tier pricing, oracle agreement |
| `specs/weregild_usage_tiers-mutant-double-count-boundary.cfg` | mutant: window includes event at `at = to` — must fail |
| `specs/weregild_usage_tiers-mutant-missing-last-event.cfg` | mutant: last ledger event is dropped — must fail |
| `specs/weregild_usage_tiers-mutant-flat-rate.cfg` | mutant: graduated mode prices everything at the first tier price — must fail |
| `specs/weregild_usage_tiers-mutant-graduated-wrong-tier.cfg` | mutant: graduated slices use the next tier's unit price — must fail |
| `specs/weregild_usage_tiers-mutant-volume-uses-graduated.cfg` | mutant: volume mode prices graduated slices — must fail |
| `specs/weregild_usage_tiers-mutant-oracle-non-identity.cfg` | mutant: independent oracle window sum off by one — must fail |
| `tools/tla_usage_tiers.sh` | gate: runs all seven configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-23 mechanism note |
| `proof/tla_usage_tiers.json` | gate record |

## Run

```sh
./tools/tla_usage_tiers.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both guards, requires TLC exit 12 on each
invariant violation, and requires `docs/TLA_USAGE_TIERS.md`, `proof/tla_usage_tiers.json` and
the `inv.toml` WER-23 mechanism note citing the model and the gate.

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
- `GraduatedOracleAgreement`: graduated charge equals the independent per-unit oracle.
- `VolumePricing`: volume mode produces one line at the reached tier price for the whole
  quantity.
- `VolumeOracleAgreement`: volume charge equals the independent reached-tier oracle.
- `TotalIsLineSum`: total is the sum of the priced lines.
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
| `weregild_usage_tiers-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 1 / 1 |

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of `total_between`,
  `rate` and `sum_lines`; the Blood functions, the full `Vec` event ledger and the decimally
  scaled quantities remain covered by the Blood tests in `weregild.model/model_tests.blood`.
- **Bounded event table and tier grid.** Five events and four tier tables with integer
  quantities; it is a bounded model check, not an unbounded proof over all Decimal inputs.
- **Rounding of `Money.mul` not modelled.** Line amounts are exact integer products; the
  single-rounding of `Money.mul` is covered by `docs/TLA_MONEY_SCALE.md` and the fee model.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
