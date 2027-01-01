# TLA+ model — locale-aware amount parsing

`WER-32` covers `weregild.format.parse_money`: reading an amount written in a locale's
convention — the locale's decimal separator and Latin or Indian grouping, non-ASCII digit
scripts, one leading or trailing own-currency marker — and returning the exact `Money` value,
with malformed text and foreign or repeated currency markers refused `std.Malformed` and
non-zero sub-minor digits refused `decimal.Inexact`. This model gives those rules a finite
exhaustive state-machine check against an independent oracle.

`specs/weregild_locale_parse.tla` models `weregild/format.blood` and `weregild/money.blood`:

- the finite locale table is `en-US` (dot decimal, Latin grouping), `fr-FR` and `de-CH`
  (comma decimal, Latin grouping), `hi-IN` (dot decimal, Indian grouping) and `ar-EG` (dot
  decimal, Latin grouping);
- the finite currency table is `EUR` (2 minor units, code `EUR`, abstract symbol `EURS`) and
  `KWD` (3 minor units, code `KWD`, abstract symbol `KWDS`);
- amounts are finite token sequences over abstract atoms: ASCII digits, Arabic-Indic,
  Extended Arabic-Indic, Devanagari and fullwidth digits, the decimal tokens `DOT`/`COMMA`,
  grouping tokens (`SP`, `NBSP`, `NNBSP`, `APOS`, `RSQ`, `ATHOU`, the non-decimal separator),
  the Arabic decimal token `ADEC`, the space-like trim tokens `LRM`/`RLM`, signs and
  currency markers (`EUR`, `KWD`, `EURS`, `KWDS` and foreign `USD`, `US$`, `GBP`, `JPY`);
- `ImplParse` mirrors `parse_money`: trim space-like tokens, strip a single leading or
  trailing own-currency code or symbol, normalise non-ASCII digits and `ADEC` to ASCII, split
  at the locale decimal token, reject a second decimal token, require well-formed groups of
  one separator kind (Latin: first group 1..3 digits, later groups 3; Indian for `hi-IN`:
  first group 1..2 digits, middle groups 2, last group 3), require ASCII digits in the
  fraction, and compute the exact minor value; non-zero digits beyond the currency's minor
  unit fail `Inexact` rather than rounding.

The finite abstraction scans 5 locales × 2 currencies × 75 catalogue inputs (750 states).
The catalogue covers plain, Latin-grouped, Indian-grouped, Indian-invalid-under-Latin,
signed, padded, trailing-zero, extra-digit, non-Latin-digit, single-marker, foreign-marker,
repeated-marker, empty, malformed-grouping and repeated-decimal inputs.

The independent oracle never calls the implementation predicates: `OracleClassify` trims,
strips one marker, normalises, splits at the decimal token, checks every integer token is a
digit or a known group token, validates group lengths from a collected group-length list with
separate Latin and Indian rules, computes the value from explicit positional weights, and
checks every extra fraction digit individually. `WrongOracle` perturbs an accepted oracle
value so `mutant-oracle-non-identity` proves agreement is not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_locale_parse.tla` | model: finite locales/currencies/inputs, `ImplParse`, `OracleClassify` and the WER-32 invariants |
| `specs/weregild_locale_parse.cfg` | main config: oracle agreement, accepted exactness, digit normalisation, malformed grouping/currency rejection, inexactness, marker stripping |
| `specs/weregild_locale_parse-mutant-bad-grouping-accepted.cfg` | mutant: grouping width checks skipped — must fail |
| `specs/weregild_locale_parse-mutant-foreign-marker-accepted.cfg` | mutant: any currency marker stripped — must fail |
| `specs/weregild_locale_parse-mutant-repeated-marker-accepted.cfg` | mutant: every matching marker stripped — must fail |
| `specs/weregild_locale_parse-mutant-wrong-digits-accepted.cfg` | mutant: non-ASCII digits normalise to the wrong digit — must fail |
| `specs/weregild_locale_parse-mutant-sub-minor-rounds.cfg` | mutant: sub-minor digits round instead of `Inexact` — must fail |
| `specs/weregild_locale_parse-mutant-oracle-non-identity.cfg` | mutant: independent oracle value off by one — must fail |
| `specs/weregild_locale_parse-mutant-trim-regressed.cfg` | mutant: implementation trim table drops NBSP/NNBSP — must fail |
| `tools/tla_locale_parse.sh` | gate: runs all eight configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-32 mechanism note |
| `proof/tla_locale_parse.json` | gate record |

## Run

```sh
./tools/tla_locale_parse.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both guards, requires TLC exit 12 on each
invariant violation, and requires `docs/TLA_LOCALE_PARSE.md`, `proof/tla_locale_parse.json`
and the `inv.toml` WER-32 mechanism note citing the model and the gate.

## Invariants checked (main config)

- `OracleAgreement`: the parsed status equals the oracle status and an accepted value equals
  the oracle value; non-accepted parses have minor zero.
- `AcceptedValuesExact`: every accepted parse equals the exact oracle minor value.
- `DigitsNormalized`: parsing an input equals parsing its ASCII digit mirror, so Arabic-Indic,
  Extended Arabic-Indic, Devanagari and fullwidth digits and the Arabic decimal separator
  normalise value-preservingly.
- `BadGroupingRejected`: every malformed-grouping / repeated-decimal input fails
  `Malformed`.
- `ForeignMarkerRejected`: every foreign-currency-marker input fails `Malformed`.
- `RepeatedMarkerRejected`: every repeated-currency-marker input fails `Malformed`.
- `EmptyRejected`: empty, sign-only, marker-only and garbage inputs fail `Malformed`.
- `InexactOnExtraDigits`: an oracle `Inexact` input (non-zero digits beyond the minor unit)
  fails `Inexact`, never rounds.
- `MarkerStripped`: a single leading or trailing own-currency marker is stripped and the
  result agrees with the oracle.
- `MarkerForeignRejected`: another currency's marker fails `Malformed`.
- `TypeOk`: finite state domains.

## Results

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_locale_parse.cfg` | no error | 751 / 750 |
| `weregild_locale_parse-mutant-bad-grouping-accepted.cfg` | `Inv` violated (expected) | 2 / 2 |
| `weregild_locale_parse-mutant-foreign-marker-accepted.cfg` | `Inv` violated (expected) | 256 / 256 |
| `weregild_locale_parse-mutant-repeated-marker-accepted.cfg` | `Inv` violated (expected) | 411 / 411 |
| `weregild_locale_parse-mutant-wrong-digits-accepted.cfg` | `Inv` violated (expected) | 681 / 681 |
| `weregild_locale_parse-mutant-sub-minor-rounds.cfg` | `Inv` violated (expected) | 181 / 181 |
| `weregild_locale_parse-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_locale_parse-mutant-trim-regressed.cfg` | `Inv` violated (expected) | 312 / 312 |

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of `parse_money`,
  `strip_currency`, `norm_digits` and `Money.parse`; the glotte locale probes, the full locale
  catalogue and the Blood tests remain the extraction evidence.
- **Abstract token alphabet.** Inputs are finite token sequences over a named alphabet, not
  raw UTF-8 bytes; byte-level boundaries and the real glotte probe formatting are covered by
  `weregild/format_parse_tests.blood`.
- **Bounded input catalogue.** 75 curated inputs across 5 locales and 2 currencies; it is a
  bounded model check, not an unbounded proof over all strings and locales.
- **i64 limits and overflow.** `std.Overflow` and `decimal.InvalidScale` are outside this
  model; the large-amount and overflow tests cover them.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
