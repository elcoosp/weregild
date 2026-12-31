# TLA+ model — proration bounds

`WER-12` covers proration bounds: for `amount >= 0` and `0 <= kept <= total`,
`0 <= prorate(amount, kept, total) <= amount`; `prorate(amount, total, total) = amount`
exactly; `total = 0` fails `std.DivByZero`; and proration is non-decreasing in `kept`.
This model checks the rule across all seven rounding modes against an independent exact
oracle.

`specs/weregild_proration.tla` models `weregild/proration.blood` (`prorate`):

- the input space is a finite abstraction: 12 amounts (`0..9999`), all 7
  `decimal.Rounding` modes (`HalfEven`, `HalfAwayFromZero`, `HalfTowardZero`,
  `TowardZero`, `AwayFromZero`, `Ceiling`, `Floor`), and `(total, kept)` pairs for
  totals `{0, 1, 2, 3, 4, 5, 7, 8}` with every `kept` in `0..total`;
- a deterministic index scan makes every reachable state one proration input with its
  result and declared failure;
- the implementation rounds `amount * kept / total` once at the minor unit with the
  requested mode, and fails `DivByZero` when `total = 0`.

The independent oracle chooses the winning integer `k` over a bounded candidate window
by minimising the exact distance `|amount * kept - k * total|` (or by the floor/ceiling
extreme), with ties decided by parity or direction, using multiplication comparisons
rather than the implementation's quotient/remainder predicate. `WrongOracle` adds one
to the oracle, proving `OracleAgreement` is not an identity copy of the implementation.

| File | Role |
| --- | --- |
| `specs/weregild_proration.tla` | model: proration inputs, implementation rounding, oracle, WER-12 invariants |
| `specs/weregild_proration.cfg` | main config: bounds, full-period identity, zero kept, DivByZero, monotonicity, oracle agreement |
| `specs/weregild_proration-mutant-ceil-over-bound.cfg` | mutant: `Ceiling` returns `q + 1` even on exact division — must fail |
| `specs/weregild_proration-mutant-negative-result.cfg` | mutant: `Floor` of a non-exact share returns `q - 1` — must fail |
| `specs/weregild_proration-mutant-full-period-off-by-one.cfg` | mutant: full period returns `amount + 1` — must fail |
| `specs/weregild_proration-mutant-wrong-rounding-mode.cfg` | mutant: every mode truncates — must fail |
| `specs/weregild_proration-mutant-div-by-zero-accepted.cfg` | mutant: `total = 0` returns 0 instead of failing `DivByZero` — must fail |
| `specs/weregild_proration-mutant-wrong-oracle.cfg` | mutant: the oracle itself is off by one (non-identity oracle) — must fail |
| `tools/tla_proration.sh` | gate: runs all seven configs, checks expected verdicts, docs, proof JSON and the WER-12 mechanism note |
| `proof/tla_proration.json` | gate record |

## Run

```sh
./tools/tla_proration.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). TLC exits 12 on an invariant violation. It fails on zero work, requires
`INVARIANT Inv` in every config, and requires `docs/TLA_PRORATION.md`,
`proof/tla_proration.json` and the `inv.toml` WER-12 mechanism note citing the model
and the gate. It also self-tests that the zero-work and missing-INVARIANT guards fail.

## Invariants checked (main config)

- `TypeOk`: state domains and bounds.
- `BoundsOk`: a successful result satisfies `0 <= prorate <= amount`.
- `FullPeriodExact`: `prorate(amount, total, total) = amount` exactly.
- `ZeroKeptZero`: `prorate(amount, 0, total) = 0`.
- `DivByZeroOk`: `total = 0` fails `DivByZero`; `total > 0` succeeds.
- `Monotone`: for `kept < total`, `prorate(amount, kept) <= prorate(amount, kept + 1)`.
- `OracleAgreement`: for `total > 0`, the result equals the independent exact oracle.

## Results (2027-01-01, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| main | no error | 3193 / 3192 |
| mutant-ceil-over-bound | Inv violated | 90 / 90 |
| mutant-negative-result | Inv violated | 266 / 266 |
| mutant-full-period-off-by-one | Inv violated | 169 / 169 |
| mutant-wrong-rounding-mode | Inv violated | 345 / 345 |
| mutant-div-by-zero-accepted | Inv violated (initial state) | 1 / 1 |
| mutant-wrong-oracle | Inv violated | 85 / 85 |
