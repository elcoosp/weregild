# weregild — locale money formats (WER-21)

`weregild.format.format_money(m, locale_tag)` renders a `Money<C>` with glotte `v0.9.1`
(15 bundled locales). The output is display text only: `Money.format(m)` (`"EUR 12.34"`) is
still the canonical form used by wire, store and PDF paths.

## Contract

- The fraction digits are always the currency's exact `Currency.minor_units()`: `2` for EUR,
  `0` for JPY/ISK/KRW, `3` for KWD, and so on. They come from `weregild.currency`, not from a
  locale default.
- Locale group and decimal separators, the minus sign, currency placement and native digits
  come from glotte's bundled numeric data.
- The three-letter ISO code (`EUR`, `USD`, `JPY`, `KWD`, `CLF`) is always printed as the
  currency marker; locale symbol styles are deliberately not used.
- `format_money` is total: it returns a `str` and never traps. Unparseable tags fall back to
  `format_money_fallback` and therefore to `Money.format`.

## Locale data (glotte v0.9.1)

The escape notation below matches the tests: `\u{a0}` NBSP, `\u{202f}` narrow NBSP,
`\u{200f}` RLM, `\u{61c}` ALM, `\u{066b}` Arabic decimal separator, `\u{066c}` Arabic
thousands separator.

| Tag | Language | Decimal sep | Group sep | Currency placement | EUR `1234.56` | EUR `-0.05` |
|---|---|---|---|---|---|---|
| `en` | English | `.` | `,` | code before | `EUR1,234.56` | `-EUR0.05` |
| `fr` | French | `,` | `\u{202f}` | code after, `\u{a0}` | `1\u{202f}234,56\u{a0}EUR` | `-0,05\u{a0}EUR` |
| `ar` | Arabic | `\u{066b}` | `\u{066c}` | `\u{200f}` prefix, code after, `\u{a0}` | `\u{200f}١٬٢٣٤٫٥٦\u{a0}EUR` | `\u{61c}-\u{200f}٠٫٠٥\u{a0}EUR` |
| `ja` | Japanese | `.` | `,` | code before | `EUR1,234.56` | `-EUR0.05` |
| `ru` | Russian | `,` | `\u{a0}` | code after, `\u{a0}` | `1\u{a0}234,56\u{a0}EUR` | `-0,05\u{a0}EUR` |
| `de` | German | `,` | `.` | code after, `\u{a0}` | `1.234,56\u{a0}EUR` | `-0,05\u{a0}EUR` |
| `es` | Spanish | `,` | `.` | code after, `\u{a0}` | `1234,56\u{a0}EUR` | `-0,05\u{a0}EUR` |
| `it` | Italian | `,` | `.` | code after, `\u{a0}` | `1234,56\u{a0}EUR` | `-0,05\u{a0}EUR` |
| `pt` | Portuguese | `,` | `.` | `\u{a0}` prefix, code before | `\u{a0}EUR1.234,56` | `-\u{a0}EUR0,05` |
| `zh` | Chinese | `.` | `,` | code before | `EUR1,234.56` | `-EUR0.05` |
| `ko` | Korean | `.` | `,` | code before | `EUR1,234.56` | `-EUR0.05` |
| `hi` | Hindi | `.` | `,` (3,2,2 grouping) | code before | `EUR1,234.56` | `-EUR0.05` |
| `pl` | Polish | `,` | `\u{a0}` | code after, `\u{a0}` | `1234,56\u{a0}EUR` | `-0,05\u{a0}EUR` |
| `tr` | Turkish | `,` | `.` | code before | `EUR1.234,56` | `-EUR0,05` |
| `id` | Indonesian | `,` | `.` | code before | `EUR1.234,56` | `-EUR0,05` |

Notes:

- `es`, `it` and `pl` do not group a four-digit integer part (`1234,56\u{a0}EUR`), but they do
  group larger values (`922.337.203.685.477,58\u{a0}EUR` for `es`/`it`, and
  `922\u{a0}337\u{a0}203\u{a0}685\u{a0}477,58\u{a0}EUR` for `pl`).
- `ar` uses Arabic-Indic digits and inserts `\u{200f}` before the number and `\u{061c}-`
  before the RLM for negative values.
- `hi` uses the Indian grouping pattern for large values, e.g. EUR `922337203685477.58`
  renders as `EUR92,23,37,20,36,85,477.58`.
- `pt` puts NBSP before the ISO code when the code is in prefix position, and `tr`/`id`
  put the code before with no space.

## Minor-unit goldens

The same locale rules apply to 0-, 3- and 4-decimal currencies. Examples from the tests:

| Currency / amount | `en` | `fr` | `de` | `ar` | `pt` | `hi` |
|---|---|---|---|---|---|---|
| JPY `1234` | `JPY1,234` | `1\u{202f}234\u{a0}JPY` | `1.234\u{a0}JPY` | `\u{200f}١٬٢٣٤\u{a0}JPY` | `\u{a0}JPY1.234` | `JPY1,234` |
| KWD `1.234` | `KWD1.234` | `1,234\u{a0}KWD` | `1,234\u{a0}KWD` | `\u{200f}١٫٢٣٤\u{a0}KWD` | `\u{a0}KWD1,234` | `KWD1.234` |
| CLF `1.2345` (synthetic 4-decimal test currency) | `CLF1.2345` | `1,2345\u{a0}CLF` | `1,2345\u{a0}CLF` | `\u{200f}١٫٢٣٤٥\u{a0}CLF` | `\u{a0}CLF1,2345` | `CLF1.2345` |

Extreme amounts are formatted exactly without trapping:

- EUR `i64::MAX` minor (`92233720368547758`): `en` → `EUR922,337,203,685,477.58`;
  `de` → `922.337.203.685.477,58\u{a0}EUR`; `pt` → `\u{a0}EUR922.337.203.685.477,58`;
  `hi` → `EUR92,23,37,20,36,85,477.58`.
- EUR `i64::MIN` minor (`-9223372036854775808`): `en` →
  `-EUR92,233,720,368,547,758.08`.
- JPY `i64::MAX` → `JPY9,223,372,036,854,775,807`; KWD `i64::MAX` →
  `KWD9,223,372,036,854,775.807`; CLF `i64::MAX` → `CLF922,337,203,685,477.5807`.
- Negative zero (`Money.neg(Money.zero(...))`, or `Money.parse("-0.00")`) renders as positive
  zero in every locale (`EUR0.00`, `0,00\u{a0}EUR`, `\u{200f}٠٫٠٠\u{a0}EUR`).

## Fallback rule

`format.blood` parses the tag with `glotte.locale.parse`. All declared parse failures
(`Malformed`, `TooLong`, `UnsupportedCalendar`) immediately return
`format_money_fallback(m)`, which is definitionally `Money.format(m)` (`"USD 1234.56"`).
No malformed tag reaches the formatter.

Adversarial inputs covered by tests include `""`, `"  "`, `"!!"`, `"en_US"`, `"en--US"`,
`"123"`, `"not a locale!"`, `"de_DE"`, a 200-character tag, and tags that are too long or
contain punctuation. A *well-formed* tag whose language has no glotte row (for example
`"xx-YY"`) is not a parse failure: glotte resolves its numeric row to the root (`en`-style)
data and the call still returns deterministic text (`EUR1,234.56` for EUR `1234.56`). This
still satisfies the no-trap contract.

## glotte v0.9.1 API decision

glotte `v0.9.1` exposes `glotte.num.format_currency_minor(minor: i64, currency: str, loc,
style, out)`, which looks up CLDR currency digits and symbols. It is deliberately not used
by `weregild.format`:

- It emits the locale currency **symbol** and CLDR placement (`$1,234.56` style), while
  weregild's contract is the ISO three-letter code (`EUR1,234.56`, `1 234,56 EUR`). Changing
  to symbols would break the existing WER-21 goldens and the canonical form used elsewhere.
- Its input is a signed `i64` minor-unit count, which cannot represent amounts produced by
  `Money.parse` that exceed `i64` minor units. `format_money` continues to format those via
  the exact decimal amount.
- The exact fraction digits are already guaranteed by `Currency.minor_units()` in
  `weregild.currency`, the single source of truth for weregild's 27 currency markers. We pass
  those digits explicitly to `glotte.num.NumberOptions`.

One glotte quirk is handled in `format.blood`: `glotte.num.format` treats `max_fraction == 3`
as a locale-default sentinel and replaces it with the locale currency maximum (`2` for these
locales). For a 3-decimal currency the code therefore passes `max_fraction = 4` (with
`min_fraction = 3`), which leaves exactly three fraction digits for the scale-3 decimal.

## Limitations

- Only the 15 locale rows bundled with glotte v0.9.1 are golden-tested: `en`, `fr`, `ar`,
  `ja`, `ru`, `de`, `es`, `it`, `pt`, `zh`, `ko`, `hi`, `pl`, `tr`, `id`. Other locales
  resolve to glotte's root row or fall back; there is no locale extension/customisation hook.
- The format uses ISO codes, not symbols, and does not support accounting parentheses or
  locale currency display names.
- The goldens are pinned to glotte v0.9.1. Upgrading glotte requires re-running
  `blood test weregild/format_tests.blood weregild/fx_edge_tests.blood weregild/fx_tests.blood`
  and updating this file and the proof artifact if any separator or placement changes.
- No binary floating point is used anywhere in the format path; amounts remain exact
  `decimal.Decimal` values.
