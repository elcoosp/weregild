# TLA+ model — FX single rounding

`WER-14` covers FX conversion: `fx.to_target` (and its `to_eur` / `eur_to` wrappers) converts an
amount through the EUR cross rate and rounds exactly once into the target currency's minor
unit; a conversion from a currency to itself is the exact identity; and an absent or unknown
currency code fails `std.Malformed`. This model gives that conversion core a finite
state-machine check against an independent exact rational oracle.

`specs/weregild_fx.tla` models `weregild/fx.blood` and the reference integer formula in
`weregild.model/model.blood` (`ref_fx_convert`):

- the finite currency table carries exact rates per EUR scaled by `10^4` — `EUR` 10000
  (2 minor digits), `USD` 10823 (2), `GBP` 8412 (2), `JPY` 1605000 (0) and `KWD` 3310 (3);
  the absent code `ZZZ` and the wrong-case code `usd` are not in the table (lookup is
  case-sensitive);
- `ImplConvert(amount, src, dst)` converts minor units through the EUR cross, rounding once
  into target minor units with symmetric half-even ties:
  `minor = round(amount * rate(to) * 10^digits(to) / (rate(from) * 10^digits(from)))`;
  the exact ratio is gcd-reduced before rounding so every intermediate stays a 32-bit
  integer;
- an absent or unknown source or target code fails `std.Malformed` and yields no amount;
- a same-currency conversion is the exact identity for every table currency.

The finite abstraction scans source currency in `{EUR, USD, GBP, JPY, KWD, ZZZ, usd}`, target
currency in the same set and amounts
`{-331, -1, 0, 1, 2, 5, 100, 331, 1234, 10000, 50000}` (539 states). The grid includes zero,
negatives, the one-minor-unit boundary, exact divisions (`10000 EUR -> 16050 JPY`,
`10000 EUR -> 9240 USD`), and the exact half tie `331` KWD minor -> `160.5` JPY that pins the
half-even direction.

The independent exact oracle never calls `ImplRound`: `OracleCandidates` enumerates the two
integers bracketing the exact rational `amount * rate(to) * 10^digits(to) /
(rate(from) * 10^digits(from))`, `OracleDist` measures the integer residual and `OracleBest`
picks the closest candidate with the even tie-break. `OracleValue` applies the `WrongOracle`
flag. Its table and rounding are written independently from the implementation, and the
`mutant-oracle-non-identity` config shows the oracle is not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_fx.tla` | model: finite currency table, EUR-cross conversion, rounding, oracle |
| `specs/weregild_fx.cfg` | main config: single rounding, error bound, identity, Malformed refusal, oracle agreement |
| `specs/weregild_fx-mutant-double-rounding.cfg` | mutant: round to EUR minor units then into target — must fail |
| `specs/weregild_fx-mutant-identity-broken.cfg` | mutant: same-currency conversion returns amount + 1 — must fail |
| `specs/weregild_fx-mutant-unknown-accepted.cfg` | mutant: an absent code defaults to EUR — must fail |
| `specs/weregild_fx-mutant-wrong-scale.cfg` | mutant: ignore the minor-digit difference — must fail |
| `specs/weregild_fx-mutant-wrong-tie-direction.cfg` | mutant: round ties away from zero — must fail |
| `specs/weregild_fx-mutant-oracle-non-identity.cfg` | mutant: the independent oracle is off by one — must fail |
| `tools/tla_fx.sh` | gate: runs all seven configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-14 mechanism note |
| `proof/tla_fx.json` | gate record |

## Run

```sh
./tools/tla_fx.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both guards, requires TLC exit 12 on each
invariant violation, and requires `docs/TLA_FX.md`, `proof/tla_fx.json` and the `inv.toml`
WER-14 mechanism note citing the model and the gate.

## Invariants checked (main config)

- `SingleRounding`: a successful conversion equals the independent exact oracle once.
- `RoundingErrorBound`: the converted minor unit is within half a target minor unit of the
  exact rational (`2 * |exact_numerator - minor * exact_denominator| <= exact_denominator`).
- `FromEqualsToIdentity`: `src = dst` for a table currency converts to itself exactly.
- `UnknownRejected`: an absent or unknown source or target code fails `std.Malformed` and
  yields no amount.
- `KnownAccepted`: every pair of table currencies converts without error.
- `OracleAgreement`: success agrees with the independent oracle.
- `TypeOk`: finite state domains.

## Results

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_fx.cfg` | no error | 540 / 539 |
| `weregild_fx-mutant-double-rounding.cfg` | `Inv` violated (expected) | 106 / 106 |
| `weregild_fx-mutant-identity-broken.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_fx-mutant-unknown-accepted.cfg` | `Inv` violated (expected) | 56 / 56 |
| `weregild_fx-mutant-wrong-scale.cfg` | `Inv` violated (expected) | 34 / 34 |
| `weregild_fx-mutant-wrong-tie-direction.cfg` | `Inv` violated (expected) | 40 / 40 |
| `weregild_fx-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 1 / 1 |

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of `fx.to_target`;
  decimal scaling, the real 14-currency table and the Blood functions remain covered by
  `weregild/fx_tests.blood`, `weregild/fx_edge_tests.blood`,
  `weregild/adversarial_edge_tests.blood` and `proof/wer14_fx.json`.
- **Bounded currency table and inputs.** Five known currencies plus two absent codes and a
  finite amount grid; it is a bounded model check, not an unbounded proof over all Decimal
  inputs. The other nine table currencies are exercised by the Blood differential against
  `ref_fx_convert`.
- **Half-even only.** The real `to_target` takes a rounding mode; this model fixes the
  half-even mode on both the implementation and the oracle, and pins the tie direction with
  the `KWD -> JPY` half tie.
- **Overflow and DivByZero paths not modelled.** The `std.Overflow` and `std.DivByZero`
  failures of the decimal arithmetic are covered by the Blood tests.
- **Dated tables not modelled.** `FxTable.from_date` and the date label are not part of the
  conversion core.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
