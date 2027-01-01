# weregild — lane contracts (parallel work)

This file is the coordination contract for the phase lanes. Shared manifests
(`workspace.blood`, `*/package.blood`, `package.lock`), `README.md`, `ARCHITECTURE.md`,
`CLAIMS.md`, `docs/STATUS.md`, `slo.toml`, `bench/` and `weregild/weregild.blood` are owned by
the coordinator. A lane writes only the files assigned to it and records its claims in its own
`docs/phases/R<n>.md`.

## Ground rules for every lane

- Blood 0.0.29: `export PATH="$HOME/.blood/bin:$PATH"`.
- English only, in code, comments, docs and tests.
- Library package `weregild` is pure: `caps: []`, no `needs`, no `std.sys.*`, no I/O.
- No binary floating point: no `f32`/`f64`, no `to_f64`/`from_f64`. All arithmetic on
  `decimal.Decimal` and `weregild.money.Money<C>`.
- No regular expressions over source or data.
- Use an isolated store database per lane so parallel compiles do not contend:
  `blood --db /tmp/wg-<lane>-db check weregild` and `blood --db /tmp/wg-<lane>-db test weregild`.
- Do not commit, push, or edit files owned by another lane. Report blockers in your final message.
- A lane is done when `blood ... check weregild`, `blood ... lint`, and `blood ... test weregild`
  are green for the whole package and its new test file passes.
- Tests live in `weregild/<lane>_tests.blood` and call the public API only.

## R0 API you build on (already shipped, committed)

Currencies: `weregild.currency` — `Currency` trait (`code`, `minor_units`, `symbol`) and
zero-sized markers with `std.Copy`: `AED AUD BGN BRL CAD CHF CNY CZK DKK EUR GBP HUF INR ISK
JPY KRW KWD MXN NOK NZD PLN RON SEK SGD TRY USD ZAR`.

```blood
@derive(Copy)
pub struct Money<C: weregild.currency.Currency + std.Copy> { .. }

// constructors
Money.zero<C>(move cur: C) -> Money<C>
Money.from_minor<C>(minor: i64, move cur: C) -> Money<C> fails { decimal.InvalidScale }
Money.from_major<C>(major: i64, move cur: C) -> Money<C> fails { decimal.InvalidScale, std.Overflow }
Money.from_decimal<C>(value: decimal.Decimal, move cur: C, rounding: decimal.Rounding)
    -> Money<C> fails { decimal.InvalidScale, std.Overflow }
Money.parse<C>(text: str, move cur: C)
    -> Money<C> fails { std.Malformed, std.Overflow, decimal.InvalidScale, decimal.Inexact }

// accessors
Money.amount, Money.minor_units, Money.currency_code, Money.symbol
Money.minor<C>(m) -> i64 fails { std.Overflow }        // cents
Money.format<C>(m) -> str                              // "EUR 12.34"

// arithmetic (all fail { decimal.InvalidScale, std.Overflow } unless noted)
Money.add, Money.sub
Money.neg, Money.abs                                     // infallible
Money.scale_by(a, factor: i64)
Money.mul(a, quantity: decimal.Decimal, rounding: decimal.Rounding)
Money.div(a, divisor: decimal.Decimal, rounding: decimal.Rounding)
    fails { decimal.InvalidScale, std.DivByZero, std.Overflow }
Money.allocate(a, weights: [u64])
    -> Vec<Money<C>> fails { decimal.InvalidScale, std.Malformed, decimal.Inexact, std.Overflow }
Money.sum(xs: [Money<C>], move cur: C)

// comparison
Money.cmp / lt / le / gt / ge / min / max / is_zero / is_negative / is_positive / exact_eq
```

Notes: markers are zero-sized and passed with `move`, e.g.
`Money.from_minor(1234i64, move weregild.currency.EUR {}) ??
  Money.zero(move weregild.currency.EUR {})`.
Rounding values are `decimal.Rounding` variants: `.HalfEven`, `.HalfAwayFromZero`,
`.HalfTowardZero`, `.TowardZero`, `.AwayFromZero`, `.Ceiling`, `.Floor`.
`Money<C>` invariants: amount scale always equals the currency's minor units, so equality is
exact. Put helper functions on the type with method syntax
`pub fn Type.name<...>(x: Type, ...) -> ...`.
`fails` sets are flat; declare every error a function can raise and propagate with `?`.

## Lane file ownership

| Lane | Owns |
|---|---|
| R1 tax | `weregild/tax.blood`, `weregild/vat*.blood`, `weregild/tax_tests.blood`, `docs/phases/R1.md` |
| R2 invoice | `weregild/invoice*.blood`, `weregild/invoice_tests.blood`, `docs/phases/R2.md` |
| R3 subscription | `weregild/subscription*.blood`, `weregild/proration*.blood`, `docs/phases/R3.md` |
| R4 usage | `weregild/usage*.blood`, `weregild/usage_tests.blood`, `docs/phases/R4.md` |
| R5 fx + locale | `weregild/fx*.blood`, `weregild/fx_tests.blood`, `weregild/format*.blood`, `docs/phases/R5.md` |
| R6 pdf + audit + cli | `weregild/audit*.blood`, `weregild/audit_tests.blood`, `weregild.pdf/`, `weregild.cli/`, `docs/phases/R6.md` |

Deps already locked in `weregild/package.blood`: `decimal`, `merkle` (both `.Blood`), and
`glotte` (GitHub `elcoosp/glotte` tag `v0.9.1`, path `glotte`). Every dep is `caps: []`.

## Claims format (for `docs/phases/R<n>.md`)

```markdown
# R<n> — <title>

## Claims
| ID | Claim | Verified by |
|---|---|---|
| C<n>-1 | ... | `weregild/<file>_tests.blood` test name |

## Gate
<what the gate binary / test proves>

## Notes
<any caveat or follow-up>
```
