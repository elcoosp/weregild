# TLA+ model — Money.parse total and exact parse/format identity

`WER-08` is the Money parse invariant: every input either fails one of the declared errors of
`Money.parse` (`std.Malformed`, `std.Overflow`, `decimal.InvalidScale`, `decimal.Inexact`) or
yields a `Money` whose canonical `Money.format` text re-parses to the same value. This model
gives the parse/format token surface a finite state-machine check against an independent exact
oracle.

`specs/weregild_money_parse.tla` models `weregild/money.blood`:

- a finite input token table covers plain digits, fractional digits, separators, signs,
  currencies `EUR` (2 minor units), `JPY` (0) and `KWD` (3), exponent forms and malformed token
  classes (empty, bare dot, sign-only, bad separator, non-digit, double dot, bad exponent,
  whitespace);
- `ImplParse(cur, sign, tok)` accepts a token only when its decimal value is exactly
  representable in the currency's minor units; malformed tokens fail `std.Malformed`, sub-minor
  precision fails `decimal.Inexact`, and exponents outside the bounded range fail
  `std.Overflow`;
- `ImplFormat(cur, minor)` emits the canonical plain decimal token with exactly the currency's
  minor-unit digits and a positive sign for zero;
- parse, format and parse-again are run for every finite input, and the accepted path must
  return the same minor value, scale and sign.

The finite abstraction scans `cur` in `{JPY, EUR, KWD}`, `sign` in `{-1, 0, 1}` and 29 token
classes (plain decimals, fractions, trailing zeros, sub-minor values, exponent forms and
malformed tokens), for 261 inputs and 261 distinct states.

The independent exact oracle never calls the implementation predicates: `OracleMinorUnits`
holds its own currency table, `OraclePow10` is a separate lookup table, `OracleParse` computes
acceptance and the minor value from its own grammar rules, and `OracleFormat` emits its own
canonical token. The `WrongOracle` flag perturbs the oracle parse so
`mutant-oracle-non-identity` shows the oracle is not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_money_parse.tla` | model: finite token classes, parse/format, independent oracle |
| `specs/weregild_money_parse.cfg` | main config: total no trap, declared errors, no silent rounding, exponent bounds, parse-format-parse identity, oracle agreement |
| `specs/weregild_money_parse-mutant-malformed-accepted.cfg` | mutant: malformed tokens accepted — must fail |
| `specs/weregild_money_parse-mutant-parse-loses-precision.cfg` | mutant: accepted parse truncates minor units — must fail |
| `specs/weregild_money_parse-mutant-format-not-parseable.cfg` | mutant: format emits a malformed token — must fail |
| `specs/weregild_money_parse-mutant-negative-zero.cfg` | mutant: zero formats with a negative sign — must fail |
| `specs/weregild_money_parse-mutant-rounding-accepted.cfg` | mutant: sub-minor digits rounded instead of Inexact — must fail |
| `specs/weregild_money_parse-mutant-oracle-non-identity.cfg` | mutant: independent parse oracle off by one — must fail |
| `tools/tla_money_parse.sh` | gate: runs all seven configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-08 mechanism note |
| `proof/tla_money_parse.json` | gate record |

## Run

```sh
./tools/tla_money_parse.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both guards, requires TLC exit 12 on each
invariant violation, and requires `docs/TLA_MONEY_PARSE.md`, `proof/tla_money_parse.json` and
the `inv.toml` WER-08 mechanism note citing the model and the gate.

## Invariants checked (main config)

- `TotalNoTrap`: every input yields an accepted `Money` or a declared error, never an
  undeclared failure.
- `MalformedRefused`: malformed token classes fail `std.Malformed`.
- `ParseOracleAgreement`: parse verdict and minor value agree with the independent exact parse
  oracle.
- `NoSilentRounding`: sub-minor precision fails `decimal.Inexact` instead of rounding.
- `ExponentBound`: accepted exponents stay in the bounded range and out-of-range exponents fail
  `std.Overflow`.
- `MinorBounds`: every accepted minor value stays bounded and carries the currency's
  minor-unit scale.
- `FormatTokenWellFormed`: an accepted `Money` formats to a parseable token.
- `ReparseIdentity`: parse -> format -> parse yields the same minor value, scale and sign.
- `FormatOracleAgreement`: format agrees with the independent format oracle.
- `NoNegativeZero`: zero formats with a positive sign.
- `TypeOk`: finite state domains.

## Results

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_money_parse.cfg` | no error | 262 / 261 |
| `weregild_money_parse-mutant-malformed-accepted.cfg` | `Inv` violated (expected) | 190 / 190 |
| `weregild_money_parse-mutant-parse-loses-precision.cfg` | `Inv` violated (expected) | 10 / 10 |
| `weregild_money_parse-mutant-format-not-parseable.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_money_parse-mutant-negative-zero.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_money_parse-mutant-rounding-accepted.cfg` | `Inv` violated (expected) | 37 / 37 |
| `weregild_money_parse-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 1 / 1 |

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of the `Money.parse`
  and `Money.format` token surface; the Blood implementation, the full decimal parser and the
  i64 overflow path remain covered by the Blood tests and the SMT proof in
  `proof/smt/wer08_parse.smt2`.
- **Bounded token table.** 29 token classes over three currencies and three signs; it is a
  bounded model check, not an unbounded proof over all strings and all `Decimal` values.
- **Not the full error set path.** `decimal.InvalidScale` is a declared error in the model but
  is never produced because every modelled currency has a fixed valid scale.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
