# TLA+ model — Money minor-unit scale invariant

`WER-18` is the Money invariant: every stored `Money` amount carries a decimal scale equal to
its currency's minor units (`JPY` 0, `EUR` 2, `KWD` 3), and currencies with 0, 2 and 3 minor
units behave accordingly. The private `amount` field and the smart constructors in
`weregild/money.blood` restore the scale after every operation, and the exhaustive
27-currency check covers the registry table. This model gives the invariant, parse, format and
arithmetic core a finite state-machine check against an independent exact oracle.

`specs/weregild_money_scale.tla` models `weregild/money.blood` and
`weregild/currency.blood`:

- the finite currency table carries `JPY` (0), `EUR` (2) and `KWD` (3);
- a stored value records `(minor, scale, currency)` and the invariant requires
  `scale = minor units`;
- `ImplParse(cur, fd, fv)` reads a plain decimal text with a fractional digit count `fd` and
  value `fv`; digits beyond the currency's minor units are refused `decimal.Inexact`, never
  rounded;
- `ImplFormat(cur, minor)` writes the canonical text with exactly the currency's minor-unit
  digits and preserves the stored value;
- `ImplAdd(c1, a, c2, b)` sums two values in the same currency exactly in minor units, keeps
  the currency's scale on the result, and refuses a currency mismatch `std.Malformed`.

The finite abstraction scans currency in `{JPY, EUR, KWD}`, minor amount in
`{-250, 0, 1, 5, 234, 1500}`, a second currency in `{JPY, EUR, KWD}`, a second amount in the
same grid, fractional digit count in `{0, 1, 2, 3, 4}` and fractional value in
`{0, 1, 5, 34, 234}` (8100 states).

The independent exact oracle never calls the implementation predicates: `OracleMinorUnits`
holds its own currency table, `OraclePow10` is a separate lookup table, `OracleParse` computes
exact acceptance and the minor amount from that table, and `OracleAdd` computes the exact
same-currency sum and mismatch refusal. The `WrongOracle` flag perturbs the oracle parse so
`mutant-oracle-non-identity` shows the oracle is not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_money_scale.tla` | model: finite currencies, stored Money values, parse/format/arithmetic, independent oracle |
| `specs/weregild_money_scale.cfg` | main config: scale invariant, extra-digit rejection, parse/format/arithmetic exactness, mismatch rejection, oracle agreement |
| `specs/weregild_money_scale-mutant-scale-drift.cfg` | mutant: stored scale drifts to minor units + 1 — must fail |
| `specs/weregild_money_scale-mutant-jpy-zero.cfg` | mutant: JPY treated as a 2-digit currency — must fail |
| `specs/weregild_money_scale-mutant-truncation3.cfg` | mutant: KWD third digit truncated — must fail |
| `specs/weregild_money_scale-mutant-currency-mismatch-accepted.cfg` | mutant: cross-currency add accepted — must fail |
| `specs/weregild_money_scale-mutant-format-rounds.cfg` | mutant: KWD format drops to 2 digits and rounds — must fail |
| `specs/weregild_money_scale-mutant-oracle-non-identity.cfg` | mutant: independent oracle parse off by one — must fail |
| `tools/tla_money_scale.sh` | gate: runs all seven configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-18 mechanism note |
| `proof/tla_money_scale.json` | gate record |

## Run

```sh
./tools/tla_money_scale.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both guards, requires TLC exit 12 on each
invariant violation, and requires `docs/TLA_MONEY_SCALE.md`, `proof/tla_money_scale.json` and
the `inv.toml` WER-18 mechanism note citing the model and the gate.

## Invariants checked (main config)

- `StoredScaleMatchesMinorUnits`: every stored value has `scale = currency minor units`.
- `ParseExtraDigitsRejected`: fractional digits beyond the currency's minor units are refused
  `decimal.Inexact`.
- `ParseOracleAgreement`: parse success and the minor amount agree with the independent exact
  oracle.
- `FormatDigitsExact`: formatted text has exactly the currency's minor-unit digits (0 for
  JPY, 2 for EUR, 3 for KWD).
- `FormatValueExact`: format preserves the stored minor value.
- `ArithmeticExact`: same-currency add is exact in minor units and the result carries the
  currency's scale.
- `CurrencyMismatchRejected`: a cross-currency add fails `std.Malformed` and adds nothing.
- `AddOracleAgreement`: add success and the minor result agree with the independent add
  oracle.
- `ArithmeticScaleExact`: an arithmetic result carries the currency's minor-unit scale.
- `TypeOk`: finite state domains.

## Results

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_money_scale.cfg` | no error | 8101 / 8100 |
| `weregild_money_scale-mutant-scale-drift.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_money_scale-mutant-jpy-zero.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_money_scale-mutant-truncation3.cfg` | `Inv` violated (expected) | 45 / 45 |
| `weregild_money_scale-mutant-currency-mismatch-accepted.cfg` | `Inv` violated (expected) | 2 / 2 |
| `weregild_money_scale-mutant-format-rounds.cfg` | `Inv` violated (expected) | 3 / 3 |
| `weregild_money_scale-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 1 / 1 |

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of the Money struct,
  smart constructors, parse, format and add; decimal scaling, the full 27-currency table, the
  remaining arithmetic and the Blood functions remain covered by the Blood tests and the
  exhaustive 27-currency check in `weregild/money_tests.blood`.
- **Bounded currency table and inputs.** Three currencies (minor units 0, 2 and 3) and a
  finite amount/parse grid; it is a bounded model check, not an unbounded proof over all
  Decimal inputs.
- **i64 limits not modelled.** Overflow behaviour (`std.Overflow`) and signed-mantissa edge
  cases are covered by `weregild/money_edge_tests.blood` and `weregild/decimal_extreme_tests.blood`.
- **Allocation, mul, div and sum not modelled.** Their exactness and conservation are checked
  by other TLA+ models (`docs/TLA_ALLOCATION.md`) and the Blood tests.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
