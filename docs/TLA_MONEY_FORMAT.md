# TLA+ model — locale money formatting

`WER-21` covers `weregild.format.format_money`: rendering a `Money<C>` in a locale's
currency style through glotte with exactly the currency's minor-unit fraction digits
(0 for JPY, 2 for EUR, 3 for KWD), and falling back to the canonical `Money.format`
(`"EUR 1234.56"`) when the locale tag cannot be parsed. This model gives those rules a
finite exhaustive state-machine check against an independent formatting oracle.

`specs/weregild_money_format.tla` models `weregild/format.blood` and
`weregild/money.blood`:

- the finite locale table is seven bundled tags (`en`, `fr`, `de`, `ar`, `ja`, `hi`,
  `ru`), three well-formed unbundled tags formatted through the glotte root style
  (`en-US`, `en-GB`, `xx-YY`), and nine unparseable tags (`""`, `"  "`, `"!!"`,
  `"en_US"`, `"en--US"`, `"123"`, `"not a locale!"`, `"de_DE"`, an abstract `LONG`);
- the finite currency table is `JPY` (0 minor units), `EUR` (2) and `KWD` (3);
- amounts are finite: `0`, `5`, `-5`, `1234`, `-1234`, `123456`, `-123456`
  and `123456789` (enough integer digits to exercise Latin and Indian grouping);
- implementation styles: `en`/`ja`/root use Latin grouping `,` and decimal `.` with
  the code prefixed (`EUR1,234.56`); `fr` uses narrow-NBSP grouping, comma decimal
  and an NBSP-suffixed code; `de` uses dot grouping and comma decimal; `ru` uses NBSP
  grouping and comma decimal; `hi` uses Indian grouping; `ar` uses Arabic-Indic
  digits, the Arabic thousands and decimal separators, a leading RLM and an
  ALM-`-`-RLM negative head; every style emits exactly `minor_units` fraction digits
  and no rounding;
- `ImplFormat` mirrors `format_money`: an unparseable tag returns `ImplFallback`,
  which is `Money.format` — `"CODE" SP [sign] integer-digits [DOT fraction-digits]`
  with no grouping and exactly the currency's minor-unit digits; a parseable tag
  renders through `ImpFormatStyle`;
- `OracleFormat` is independent: it has its own tag-validity set, style table,
  currency table, positional digit extraction (`OracleDigitAt`), right-to-left
  chunked grouping (`OracleLatinChunks`, `OracleIndianChunks`) and fallback builder,
  and never calls an implementation predicate. The `WrongOracle` flag appends a
  marker token so `mutant-oracle-non-identity` proves the oracle is not an identity
  copy of the implementation;
- `ParseRendered` strips the locale sign/RLM head and currency code, converts the
  digit script, splits at the locale decimal separator and returns the exact minor
  amount and fraction-digit count; `GroupingPlacement` checks the structural group
  lengths (Latin: first 1..3, later exactly 3; Indian: first 1..2, middle 2, last 3)
  and the decimal placement.

The finite abstraction scans 19 tags × 3 currencies × 8 amounts (456 states).

| File | Role |
| --- | --- |
| `specs/weregild_money_format.tla` | model: finite tags/currencies/amounts, `ImpFormat`, `OracleFormat`, `ParseRendered`, `GroupingPlacement` and the WER-21 invariants |
| `specs/weregild_money_format.cfg` | main config: oracle agreement, exact minor-unit digits, grouping/decimal placement, determinism, fallback, no rounding, output re-parse |
| `specs/weregild_money_format-mutant-wrong-digits.cfg` | mutant: rendered digits shifted by one — must fail |
| `specs/weregild_money_format-mutant-bad-grouping.cfg` | mutant: grouping separators every two digits — must fail |
| `specs/weregild_money_format-mutant-no-fallback.cfg` | mutant: unparseable tag formatted through the root style — must fail |
| `specs/weregild_money_format-mutant-rounding-format.cfg` | mutant: glotte path rounds to whole units — must fail |
| `specs/weregild_money_format-mutant-wrong-currency-symbol.cfg` | mutant: currency code rendered as USD — must fail |
| `specs/weregild_money_format-mutant-oracle-non-identity.cfg` | mutant: independent oracle appends a marker token — must fail |
| `tools/tla_money_format.sh` | gate: runs all seven configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-21 mechanism note |
| `proof/tla_money_format.json` | gate record |

## Run

```sh
./tools/tla_money_format.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both guards, requires TLC exit 12 on each
invariant violation, and requires `docs/TLA_MONEY_FORMAT.md`, `proof/tla_money_format.json`
and the `inv.toml` WER-21 mechanism note citing the model and the gate.

## Invariants checked (main config)

- `OracleAgreement`: the implementation output equals the independent oracle output.
- `NoRounding`: a valid locale output re-parses to the exact input minor amount, so no
  value is rounded, truncated or lost.
- `MinorDigitsExact`: a valid locale output carries exactly the currency's minor-unit
  fraction digits (0 for JPY, 2 for EUR, 3 for KWD).
- `PlacementOk`: one locale decimal separator when `mu > 0` and none when `mu = 0`,
  exactly `mu` fraction digits, and well-formed Latin or Indian grouping.
- `Deterministic`: two renders of the same state are identical.
- `FallbackOnInvalid`: an unparseable tag renders the canonical `Money.format` string.
- `CurrencySymbol`: a valid locale output carries the currency's own code token.
- `TypeOk`: finite state domains and bounds.

## Results

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_money_format.cfg` | no error | 457 / 456 |
| `weregild_money_format-mutant-wrong-digits.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_money_format-mutant-bad-grouping.cfg` | `Inv` violated (expected) | 172 / 172 |
| `weregild_money_format-mutant-no-fallback.cfg` | `Inv` violated (expected) | 11 / 11 |
| `weregild_money_format-mutant-rounding-format.cfg` | `Inv` violated (expected) | 77 / 77 |
| `weregild_money_format-mutant-wrong-currency-symbol.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_money_format-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 1 / 1 |

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of `format_money`,
  `format_money_fallback`, `Money.format` and locale style; the glotte v0.4.0 goldens, the
  complete fifteen-locale catalogue and the Blood tests remain the extraction evidence.
- **External CLDR data.** Locale separators, native digits, currency placement and sign
  marks are glotte data; the model pins one style abstraction per locale, not glotte's
  full CLDR table. T4 residue (`proof/wer21_format.json`) stays justified for the dataset.
- **Bounded input catalogue.** 19 tags × 3 currencies × 8 amounts; it is a bounded model
  check, not an unbounded proof over all tags, amounts and locales.
- **tokens, not bytes.** Outputs are token sequences over NamedAtoms (RLM, ALM, NBSP,
  NNBSP, ATHOU, ADEC, digits, codes), not raw UTF-8.
- **i64 limits and overflow.** `std.Overflow` and `decimal.InvalidScale` are outside this
  model; the large-amount and extreme i64 tests cover them.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
