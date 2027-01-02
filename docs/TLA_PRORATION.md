# TLA+ model — proration bounds

`WER-12` covers proration bounds: for `amount >= 0` and `0 <= kept <= total`,
`0 <= prorate(amount, kept, total) <= amount`; `prorate(amount, total, total) = amount`
exactly; `total = 0` fails `std.DivByZero`; and proration is non-decreasing in `kept`.
This model checks the rule across all seven rounding modes against a structurally
independent exact oracle, and reaches past the 4-digit minor ceiling so a saturation bug
cannot hide under it.

`specs/weregild_proration.tla` models `weregild/proration.blood` (`prorate`):

- the input space is a finite abstraction: 13 amounts (`0..10000`, one past the
  4-digit minor ceiling), all 7 `decimal.Rounding` modes (`HalfEven`,
  `HalfAwayFromZero`, `HalfTowardZero`, `TowardZero`, `AwayFromZero`, `Ceiling`,
  `Floor`), and `(total, kept)` pairs for totals `{0, 1, 2, 3, 4, 5, 7, 8}` with every
  `kept` in `0..total`;
- a deterministic index scan makes every reachable state one proration input with its
  result and declared failure;
- the implementation rounds `amount * kept / total` once at the minor unit with the
  requested mode, and fails `DivByZero` when `total = 0`.

The independent oracle lives in its own `ORACLE-BEGIN`/`ORACLE-END` block and calls no
implementation symbol, input table or implementation mutant flag, and uses neither
`\div` nor `%`. `OracleFloor` finds the floor `k` over its own candidate window by exact
multiplication inequalities (`k * total <= amount * kept` and
`(k + 1) * total > amount * kept`); `OracleRound` picks the mode result by on-product
remainder comparisons and a multiplication parity test (`OracleParityEven`).
`WrongOracle` adds one to the oracle, proving `OracleAgreement` is not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_proration.tla` | model: proration inputs, implementation rounding, oracle, WER-12 invariants |
| `specs/weregild_proration.cfg` | main config: bounds, full-period identity, zero kept, DivByZero, monotonicity, oracle agreement |
| `specs/weregild_proration-mutant-ceil-over-bound.cfg` | mutant: `Ceiling` returns `q + 1` even on exact division — must fail |
| `specs/weregild_proration-mutant-negative-result.cfg` | mutant: `Floor` of a non-exact share returns `q - 1` — must fail |
| `specs/weregild_proration-mutant-full-period-off-by-one.cfg` | mutant: full period returns `amount + 1` — must fail |
| `specs/weregild_proration-mutant-wrong-rounding-mode.cfg` | mutant: every mode truncates — must fail |
| `specs/weregild_proration-mutant-div-by-zero-accepted.cfg` | mutant: `total = 0` returns 0 instead of failing `DivByZero` — must fail |
| `specs/weregild_proration-mutant-tie-always-up.cfg` | mutant: `HalfEven` ties always round up instead of to even — must fail only via `OracleAgreement` |
| `specs/weregild_proration-mutant-minor-capped-at-9999.cfg` | mutant: results above 9999 saturate to 9999 — must fail (inert over the previous 9999-ceiling inputs) |
| `specs/weregild_proration-mutant-wrong-oracle.cfg` | mutant: the oracle itself is off by one (non-identity oracle) — must fail |
| `tools/tla_proration.sh` | gate: runs all nine configs, checks expected verdicts, self-tests the zero-work and missing-INVARIANT guards, checks oracle structural independence and self-tests that `OracleAgreement` is load-bearing, and checks docs, proof JSON and the WER-12 mechanism note |
| `proof/tla_proration.json` | gate record |

## Run

```sh
./tools/tla_proration.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). TLC exits 12 on an invariant violation. It fails on zero work, requires
`INVARIANT Inv` in every config, and requires `docs/TLA_PRORATION.md`,
`proof/tla_proration.json` and the `inv.toml` WER-12 mechanism note citing the model
and the gate. It self-tests that the zero-work and missing-INVARIANT guards fail, checks
the `ORACLE-BEGIN`/`ORACLE-END` block statically (no implementation symbol, input table,
implementation mutant flag, `\div` or `%`, and its own `OracleCandidates`/`OracleFloor`/
`OracleParityEven`/`OracleRound`/`OracleProrate`), rejects a leaking oracle in its own
self-test, and self-tests that `OracleAgreement` is load-bearing: the tie-always-up
mutant fails with the clause and escapes with the clause removed from `Inv`.

## Invariants checked (main config)

- `TypeOk`: state domains and bounds.
- `BoundsOk`: a successful result satisfies `0 <= prorate <= amount`.
- `FullPeriodExact`: `prorate(amount, total, total) = amount` exactly.
- `ZeroKeptZero`: `prorate(amount, 0, total) = 0`.
- `DivByZeroOk`: `total = 0` fails `DivByZero`; `total > 0` succeeds.
- `Monotone`: for `kept < total`, `prorate(amount, kept) <= prorate(amount, kept + 1)`.
- `OracleAgreement`: for `total > 0`, the result equals the independent exact oracle.

The `MinorCappedAt9999` mutant is inert over the previous 12-amount, 9999-ceiling input
space (the old model passes it with `No error has been found` over 3193/3192 states);
adding amount `10000` makes the hardened model catch it. The `TieAlwaysUp` mutant keeps
every other invariant true and is caught only by `OracleAgreement`.

## Results (2027-01-02, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| main | no error | 3459 / 3458 |
| mutant-ceil-over-bound | Inv violated | 97 / 97 |
| mutant-negative-result | Inv violated | 287 / 287 |
| mutant-full-period-off-by-one | Inv violated | 183 / 183 |
| mutant-wrong-rounding-mode | Inv violated | 373 / 373 |
| mutant-div-by-zero-accepted | Inv violated (initial state) | 1 / 1 |
| mutant-tie-always-up | Inv violated | 372 / 372 |
| mutant-minor-capped-at-9999 | Inv violated | 267 / 267 |
| mutant-wrong-oracle | Inv violated | 92 / 92 |
