# TLA+ model — single rounding of money operations

`WER-06` requires that every money operation rounds once directly into the currency's minor
unit with the declared `decimal.Rounding` mode, that ties and half-cases are exact, and that
`Money.parse` is exact (no silent rounding). This model covers `Money.from_decimal`
(rescale), `Money.mul`, `Money.div`, `Money.parse` and `Money.format` from
`weregild/money.blood` over a finite grid of currencies (`JPY` 0, `EUR` 2, `KWD` 3), five
rounding modes (`HalfEven`, `HalfAwayFromZero`, `Floor`, `Ceiling`, `TowardZero`), exact
decimal inputs including ties and the double-rounding witness, and parse texts with excess
fractional digits. It checks the model against an independent rounding and parse oracle and
pins six plausible regressions.

`specs/weregild_single_rounding.tla` models `weregild/money.blood`'s rounding contract:

- `Money.from_decimal` rescales a decimal `m / 10^s` once directly into the currency's minor
  units with the caller's rounding mode;
- `Money.mul` and `Money.div` round the exact rational product/quotient once directly into
  minor units, with a zero divisor rejected (`DivByZero`);
- a half case (`2 * remainder = denominator`) follows the mode's tie rule exactly;
- `Money.parse` accepts an exact decimal only when its fractional digits fit the currency's
  minor units (or the excess digits are zero); otherwise it fails `Inexact` and never rounds
  silently;
- every result, including the formatted text, carries exactly the currency's minor-unit
  scale and format preserves the stored value.

The finite abstraction scans one operation per state with a deterministic index:
`Rescale` (3 currencies x 5 modes x 16 mantissas x 5 scales), `Mul` (3 x 5 x 10 amounts x 8
quantity mantissas x 4 quantity scales), `Div` (3 x 5 x 10 amounts x 7 divisors x 4 scales,
including a zero divisor) and `Parse` (3 currencies x 5 fractional digit counts x 10
fractional values), 10350 reachable inputs in total. The grid includes exact ties
(`1250/10^4` into cents, `5*5/10`, ...), the double-rounding witness `1251/10^4` into cents
(13 rounded once, 12 rounded twice), negative values and every currency scale.

The independent oracle never calls the implementation predicates. `OracleRound` scans the
two non-negative magnitude candidates around `floor(|num|/den)` and selects one by
multiplication bound checks (`Floor`, `Ceiling`, `TowardZero`) or distance comparisons with
an explicit tie rule (`HalfEven`, `HalfAwayFromZero`). `OracleTie` is a separate closed-form
tie rule. `OracleParse`, `OracleRescale`/`OracleRun` derive the full outcome from
`OracleMinorUnits` and `OraclePow10` lookup tables. The `WrongOracle` mutant makes the oracle
off by one, proving the agreement invariants are not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_single_rounding.tla` | model: rescale, mul, div, parse, format, independent oracle and WER-06 invariants |
| `specs/weregild_single_rounding.cfg` | main config: no mutants enabled |
| `specs/weregild_single_rounding-mutant-double-rounding.cfg` | mutant: rounds twice through a finer intermediate scale — must fail |
| `specs/weregild_single_rounding-mutant-tie-wrong-direction.cfg` | mutant: a half tie breaks the wrong way — must fail |
| `specs/weregild_single_rounding-mutant-wrong-scale.cfg` | mutant: result and format digit count drift by one — must fail |
| `specs/weregild_single_rounding-mutant-parse-rounds.cfg` | mutant: parse rounds excess digits instead of rejecting — must fail |
| `specs/weregild_single_rounding-mutant-ceil-floor-swapped.cfg` | mutant: `Ceiling` and `Floor` are swapped — must fail |
| `specs/weregild_single_rounding-mutant-oracle-non-identity.cfg` | mutant: the independent oracle is off by one (non-identity) — must fail |
| `tools/tla_single_rounding.sh` | gate: runs all seven configs, checks expected verdicts, docs, proof JSON and the WER-06 mechanism note |
| `proof/tla_single_rounding.json` | gate record |

## Run

```sh
./tools/tla_single_rounding.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). TLC exits 12 on an invariant violation. It fails on zero work (no configs or
no generated states), requires `INVARIANT Inv` in every config, self-tests both guards,
requires exit 12 on each mutant, and requires `docs/TLA_SINGLE_ROUNDING.md`,
`proof/tla_single_rounding.json` and the `inv.toml` WER-06 mechanism note citing the model
and the gate.

## Invariants checked (main config)

- `ResultAgreement`: every implementation outcome (`res`, `ok`, `reason`) equals the
  independent oracle outcome for the operation.
- `SingleRounding`: a rounding operation's result equals the direct single rounding of its
  exact rational by the independent oracle (one rounding only).
- `TiesExact`: on an exact half case the result equals the mode's tie rule (`OracleTie`).
- `OutputScaleEqualsCurrency`: every result scale equals the currency's minor units.
- `ParseRejectsExcessDigits`: excess non-zero fractional digits fail with `Inexact`.
- `ParseExactAccepted`: exact text is accepted with the exact minor-unit amount.
- `FormatDigitsExact`: formatted text carries the currency's minor-unit digits.
- `FormatValuePreserved`: format preserves the stored value.
- `DivByZeroRejected`: a zero divisor fails `DivByZero`.
- `DeterministicRound`: replaying the state input reproduces the stored result.
- `RepresentationInvariant`: rescaling `m / 10^s` and `10m / 10^(s+1)` agree (rounding
  determinism under equivalent representations).
- `TypeOk`: finite state domains and bounds.

## Results (2027-01-01, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_single_rounding.cfg` | no error | 10351 / 10350 |
| `weregild_single_rounding-mutant-double-rounding.cfg` | `Inv` violated (expected) | 481 / 481 |
| `weregild_single_rounding-mutant-tie-wrong-direction.cfg` | `Inv` violated (expected) | 301 / 301 |
| `weregild_single_rounding-mutant-wrong-scale.cfg` | `Inv` violated (initial state, expected) | 1 / 1 |
| `weregild_single_rounding-mutant-parse-rounds.cfg` | `Inv` violated (expected) | 10219 / 10219 |
| `weregild_single_rounding-mutant-ceil-floor-swapped.cfg` | `Inv` violated (expected) | 247 / 247 |
| `weregild_single_rounding-mutant-oracle-non-identity.cfg` | `Inv` violated (initial state, expected) | 1 / 1 |

No new implementation defect was found; the model confirms `WER-06` and pins six plausible
regressions of the rounding, tie, scale and parse paths.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of
  `weregild/money.blood` and the `decimal` rounding contract; the real code is covered by
  `weregild/money_edge_tests.blood`, the differential tests against `weregild.model` and the
  SMT bounds in `proof/smt/wer06_*.smt2`.
- **Bounded domain.** 10350 inputs over small grids; the full `i64` range and wide decimal
  mantissas are covered by the implementation tests and the SMT proofs.
- **Five of seven rounding modes.** `HalfTowardZero` and `AwayFromZero` are not modelled; the
  other five share the same sign/magnitude structure.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
