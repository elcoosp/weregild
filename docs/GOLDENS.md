# weregild — golden expectations catalogue

This catalogue lists the literal expectations asserted by the test suite so an implementer
can check a change against the exact strings without reading every test file. Every row is
copied from a test in this repository; the path and test title identify the assertion
(`File → test`). Paths are relative to the repository root, and test titles are the exact
strings passed to `test "..."` (including multi-line store titles).

Conventions:

- `Money.format` output is `CODE amount` with the currency's minor-unit digits (`EUR 12.34`,
  `JPY 1500`, `KWD 1.234`, negative `-0.05`).
- Locale strings with invisible Unicode characters are shown in their Blood escape form
  (`\u{202f}` = narrow no-break space, `\u{a0}` = no-break space, `\u{200f}` = right-to-left
  mark, `\u{61c}` = Arabic letter mark), matching the source literal.
- All monetary expectations are exact decimal text. No test in this repo uses binary float.
- The INV-id cited by each test is visible in `proof/INV_MAP.md`.

## 1. VAT rates (EU-27 table)

| Golden | Exact expectation | Asserted by |
|---|---|---|
| France standard | `bps == 2000`, `VatRate.text == "20.00"` | `weregild/tax_tests.blood` → `vat standard rates golden FR DE LU HU IE` |
| Germany standard | `bps == 1900`, `"19.00"` | same test |
| Luxembourg standard | `bps == 1700`, `"17.00"` | same test |
| Hungary standard | `bps == 2700`, `"27.00"` | same test |
| Ireland standard | `bps == 2300`, `"23.00"` | same test |
| France reduced | `bps == 550`, `"5.50"` | `weregild/tax_tests.blood` → `vat reduced rates golden FR 5.5 and DE 7` |
| Germany reduced | `bps == 700`, `"7.00"` | same test |
| Finland reduced | `bps == 1000` | same test |
| Romania reduced | `bps == 1100` | same test |
| France super reduced | `bps == 210`, `"2.10"` | `weregild/tax_tests.blood` → `vat super reduced and parking rates` |
| Luxembourg super reduced | `bps == 300` | same test |
| Italy super reduced | `bps == 400` | same test |
| Austria parking | `bps == 1300` | same test |
| Belgium parking | `bps == 1200` | same test |
| Luxembourg parking | `bps == 1400` | same test |
| Absent categories | `rule_for(.DK, .Reduced) is .None`, `rule_for(.DE, .SuperReduced) is .None`, `rule_for(.DE, .Parking) is .None` | same test |
| Zero / exempt | `rule_for(.FR, .Zero).bps == 0`, `rule_for(.DE, .Exempt).bps == 0` | `weregild/tax_tests.blood` → `vat zero and exempt categories are zero rated` |
| OSS destination | `oss_rule_for(.FR, .Reduced).bps == 550`; `(.DE, .Standard) == 1900`; `(.HU, .Standard) == 2700`; `effective_rate(.FR, .Standard, .IntraEuB2C) == 2000` | `weregild/tax_tests.blood` → `vat oss destination principle uses the buyer member state rate` |
| Rate text consistency | FR reduced `"5.50"`, FR super `"2.10"`, `VatRate.ZERO` `"0.00"`, `oss_rule_for(.LU, .Parking).bps == 1400` | `weregild/tax_edge_tests.blood` → `h2t vat table codes names and rate text stay consistent` |

The full 27-row table is also cross-checked exhaustively: every `(country, category,
rounding)` cell is compared against `weregild.model` in
`weregild.model/model_tests.blood` → `WER-11 VAT table x category x rounding differential
against model`, and every standard rate computes tax with `minor(tax) == standard_bps` for
`net = EUR 100.00` in `weregild/tax_edge_tests.blood` → `h2t every EU-27 standard rate
computes tax and gross identity`.

## 2. Rounding ties and single rounding

| Scenario | Exact expectation | Asserted by |
|---|---|---|
| `19.99 × 3.500` (HalfEven) | `EUR 69.96` | `weregild/money_tests.blood` → `money mul rounds once at minor unit` |
| `from_decimal("0.005", HalfEven)` | `EUR 0.00` | same test |
| `from_decimal("0.005", HalfAwayFromZero)` | `EUR 0.01` | same test |
| `0.10 / 3` (HalfEven) | `EUR 3.33` | `weregild/money_tests.blood` → `money div and div by zero` |
| `0.01 × 0.5` HalfEven / HalfAwayFromZero | `EUR 0.00` / `EUR 0.01` | `weregild/money_edge_tests.blood` → `edge mul ties half-even versus half-away` |
| `-0.01 × 0.5` HalfEven / HalfAwayFromZero / Floor / Ceiling | `EUR 0.00` / `EUR -0.01` / `EUR -0.01` / `EUR 0.00` | same test |
| `100.00 × 0.123456789012345678901234` | `EUR 12.35` | `weregild/money_edge_tests.blood` → `edge mul by negative and long fraction` |
| `1.00 × 0.333333333333333333333333` | `EUR 0.33` | same test |
| `0.01 / 2` HalfEven / HalfAwayFromZero | `EUR 0.00` / `EUR 0.01` | `weregild/money_edge_tests.blood` → `edge div ties half-even versus half-away` |
| `0.03 / 2` HalfEven / HalfTowardZero | `EUR 0.02` / `EUR 0.01` | same test |
| `-0.01 / 2` HalfAwayFromZero / HalfEven | `EUR -0.01` / `EUR 0.00` | same test |
| `tax_on(EUR 0.05, 1000 bps)` HalfEven / HalfAwayFromZero | `EUR 0.00` / `EUR 0.01` | `weregild/tax_tests.blood` → `vat tax_on rounds half-even and half-away at the cent` |
| `tax_on(EUR 0.25, 1000 bps)` HalfEven / HalfAwayFromZero | `EUR 0.02` / `EUR 0.03` | same test |
| `tax_on(EUR -0.25, 1000 bps)` HalfEven / HalfAwayFromZero | `EUR -0.02` / `EUR -0.03` | same test |
| `tax_from_gross(EUR 0.03, FR 20%)` HalfEven / HalfAwayFromZero | `EUR 0.00` / `EUR 0.01` | `weregild/tax_tests.blood` → `vat tax_from_gross rounds once at an exact half cent` |
| `tax_on(EUR 0.25, 1000 bps)` HalfEven / HalfAwayFromZero / HalfTowardZero / Ceiling / Floor | `EUR 0.02` / `EUR 0.03` / `EUR 0.02` / `EUR 0.03` / `EUR 0.02` | `weregild/tax_edge_tests.blood` → `h2t half-cent ties respect every rounding mode` |
| `tax_on(EUR -0.25, 1000 bps)` Ceiling / Floor | `EUR -0.02` / `EUR -0.03` | same test |
| `tax_on(JPY 1025, 1000 bps)` HalfEven / HalfAwayFromZero | `JPY 102` / `JPY 103` | `weregild/tax_tests.blood` → `vat tax rounds into whole yen for a zero-decimal currency`; also `weregild/tax_edge_tests.blood` → `h2t zero-decimal JPY and three-decimal KWD tax and round trip` |
| `prorate(EUR 1.00, 1, 8)` HalfEven / HalfAwayFromZero | `EUR 0.12` / `EUR 0.13` | `weregild/subscription_tests.blood` → `r3 prorate half-even and half-away rounding` |
| `prorate(EUR 1.08, 1, 8)` HalfEven / HalfAwayFromZero | `EUR 0.14` / `EUR 0.14` | same test |
| `eur_to(EUR 1.00, JPY)` HalfEven / HalfAwayFromZero / Ceiling / Floor | `JPY 160` / `JPY 161` / `JPY 161` / `JPY 160` | `weregild/fx_edge_tests.blood` → `h5 fx JPY and KWD half rounding ties` |
| `eur_to(EUR 1.50, KWD)` HalfEven / HalfAwayFromZero | `KWD 0.496` / `KWD 0.497` | same test |
| `usage rate(EUR 0.01 × 0.5)` HalfEven / HalfAwayFromZero | `EUR 0.00` / `EUR 0.01` | `weregild/usage_tests.blood` → `usage rating rounds once per tier into minor units` |

## 3. Tax arithmetic goldens

| Scenario | Exact expectation | Asserted by |
|---|---|---|
| `tax_on(EUR 100.00, FR std)`, `(19.99, DE std)`, `(19.99, FR std)`, `(123.45, LU std)`, `(100.00, HU std)`, `(42.00, IE std)`, `(10.00, FR red)`, `(10.00, DE red)` | `EUR 20.00`, `EUR 3.80`, `EUR 4.00`, `EUR 20.99`, `EUR 27.00`, `EUR 9.66`, `EUR 0.55`, `EUR 0.70` | `weregild/tax_tests.blood` → `vat tax_on standard goldens` |
| `tax_from_gross(EUR 120.00, FR std)`, `(12.00, FR std)`, `(10.00, DE std)` | `EUR 20.00`, `EUR 2.00`, `EUR 1.60` | `weregild/tax_tests.blood` → `vat tax_from_gross goldens` |
| `breakdown(EUR 19.99, FR std)` | net `EUR 19.99`, tax `EUR 4.00`, gross `EUR 23.99` | `weregild/tax_tests.blood` → `vat breakdown golden` |
| Mixed-rate invoice (FR std/reduced/super, exempt, reverse charge): line taxes | `EUR 11.99`, `EUR 2.48`, `EUR 0.42`, `EUR 0.00`, `EUR 0.00` | `weregild/tax_tests.blood` → `vat invoice with mixed lines sums exactly` |
| Same mixed-rate basket totals | subtotal `EUR 424.95`, tax `EUR 14.89`, total `EUR 439.84` | same test |
| Reverse charge `apply(EUR 100.00, .DE, .Standard, .IntraEuB2BReverseCharge)` | tax `EUR 0.00`, gross `EUR 100.00`, `rate.bps == 0`, treatment `.IntraEuB2BReverseCharge` | `weregild/tax_tests.blood` → `vat reverse charge yields zero tax and keeps the treatment tag` |
| Export / exempt `apply` | tax `EUR 0.00`, gross `EUR 199.99` / `EUR 50.00` | `weregild/tax_tests.blood` → `vat export and exempt yield zero tax` |
| Domestic `apply(EUR 100.00, .FR, .Standard)`, `(.DE, .Reduced)` | tax `EUR 20.00` / `EUR 7.00`, gross `EUR 120.00` / `EUR 107.00` | `weregild/tax_tests.blood` → `vat domestic taxable uses the local member state rate` |
| Intra-EU B2C `.FR`, `.HU`, `.DE` reduced on `EUR 100.00` | tax `EUR 20.00`, `EUR 27.00`, `EUR 7.00` | `weregild/tax_tests.blood` → `vat intra_eu_b2c applies the destination member state rate` |
| Missing rate `.DK` + `.Reduced` through `apply` | fails `weregild.vat.NoSuchRate { country: .DK, category: .Reduced }` | `weregild/tax_tests.blood` → `vat apply fails when the member state has no such rate` |
| 100% / 125% / u32-max rates (net `EUR 10.00`) | tax `EUR 10.00`, `EUR 12.50`, `EUR 4294967.30`; max rate text `"42949672.95"`; `tax_from_gross(EUR 1000.00, max) == EUR 1000.00` | `weregild/tax_edge_tests.blood` → `h2t basis point extremes zero hundred percent above hundred percent and u32 max` |
| `breakdown(KWD 1.234, FR 20%)` | tax `KWD 0.247`, gross `KWD 1.481`, `tax_from_gross(gross) == KWD 0.247` | `weregild/tax_edge_tests.blood` → `h2t zero-decimal JPY and three-decimal KWD tax and round trip` |
| `breakdown(JPY 1025, 1000 bps)` | tax `JPY 102`, gross `JPY 1127`, `tax_from_gross(gross) == JPY 102`, net `JPY 1025` | same test |
| Zero / negative net: `breakdown(-100.00, FR std)` | tax `EUR -20.00`, gross `EUR -120.00`; `tax_from_gross(-120.00, FR std) == EUR -20.00`; `-45.00` at FR reduced → `EUR -2.48` | `weregild/tax_edge_tests.blood` → `h2t zero and negative net compute signed tax and gross identity` |

## 4. Invoice example totals

| Scenario | Exact expectation | Asserted by |
|---|---|---|
| Line `Hosting`, qty `3.5`, price `19.99`, VAT `2000` | net `EUR 69.96`, tax `EUR 13.99`, gross `EUR 83.95` | `weregild/invoice_tests.blood` → `invoice line net tax gross exact` |
| Line tax ties: `0.05` at 10% / 30% | `EUR 0.00` / `EUR 0.02` | `weregild/invoice_tests.blood` → `invoice line tax rounds once half even` |
| Lines `Hosting 1×100.00@20%`, `Support 2.5×40.00@10%`, `Setup 1×99.99@21%` | subtotal `EUR 299.99`, tax `EUR 51.00`, total `EUR 350.99` | `weregild/invoice_tests.blood` → `invoice totals multiple lines with mixed vat` |
| Empty draft totals | `EUR 0.00` subtotal, tax and total | `weregild/invoice_tests.blood` → `invoice totals of empty draft are zero` |
| Recomputed on demand (add `Setup 1×99.99@21%` to `100.00@20%`) | subtotal `EUR 199.99`, total `EUR 240.99` | `weregild/invoice_tests.blood` → `invoice totals recomputed on demand` |
| Credit line `-2 × 50.00 @20%`; `-1.5 × 19.99 @20%` | net/tax/gross `EUR -100.00 / -20.00 / -120.00`; `EUR -29.98 / -6.00 / -35.98` | `weregild/invoice_edge_tests.blood` → `h2i credit note negative quantity computes signed net tax gross` |
| Positive + credit line cancel | subtotal `EUR 0.00`, tax `EUR 0.00`, total `EUR 0.00` | `weregild/invoice_edge_tests.blood` → `h2i credit note cancels a positive line to exact zero totals` |
| Zero-qty line contributes nothing | line count 2; subtotal `EUR 100.00`, tax `EUR 20.00`, total `EUR 120.00` | `weregild/invoice_edge_tests.blood` → `h2i zero quantity line contributes nothing and keeps line count` |
| 125 identical lines `1×1.11@19%` | subtotal `EUR 138.75`, tax `EUR 26.25`, total `EUR 165.00` | `weregild/invoice_edge_tests.blood` → `h2i one hundred twenty five lines sum exactly` |
| Fractional quantities `2.5×19.99@20%` and `0.3333×300.00@20%` | `49.98 / 10.00 / 59.98` and `99.99 / 20.00 / 119.99` | `weregild/invoice_edge_tests.blood` → `h2i fractional quantity rounds line net once half even` |
| JPY lines `1025@10%`, `2×1000@10%`; KWD lines `1.234@20%`, `2×0.555@5%` | JPY `3025 / 302 / 3327`; KWD `2.344 / 0.303 / 2.647` | `weregild/invoice_edge_tests.blood` → `h2i zero-decimal JPY and three-decimal KWD invoices sum exactly` |
| VAT bps extremes `0`, `12500`, `20000`, `4294967295` on `100.00` | tax `EUR 0.00`, `EUR 125.00`, `EUR 20.00`, `EUR 429496.73`; total with 125% line `EUR 325.00` | `weregild/invoice_edge_tests.blood` → `h2i vat bps zero and above one hundred percent` |
| Mixed-rate basket (FR std/red/super, DE std, IE red) | subtotal `EUR 258.28`, tax `EUR 36.89`, total `EUR 295.17` | `weregild/integration_tests.blood` → `h2x mixed rate basket matches tax breakdown per line and totals` |
| Invoice replay text | `INV-REPLAY\|1\|EUR 100.00\|EUR 20.00\|EUR 120.00` | `weregild/integration_tests.blood` → `h2x invoice book issue pay replays byte identical outcomes` |
| Proration credit line on invoice | credit `66.67`; credit net `EUR -66.67`; subtotal `EUR 33.33`, tax `EUR 6.67`, total `EUR 40.00` | `weregild/integration_tests.blood` → `h2x proration credit line feeds invoice totals` |
| Usage rollup line on invoice (`EUR 1.10`, DE 19%) | subtotal `EUR 1.10`, tax `EUR 0.21`, total `EUR 1.31` | `weregild/integration_tests.blood` → `h2x usage rating total feeds invoice line` |
| Reverse-charge invoice | subtotal `EUR 100.00`, tax `EUR 0.00`, total `EUR 100.00` | `weregild/integration_tests.blood` → `h2x reverse charge invoice and apply both yield zero tax` |
| Billing full run: `Pro plan 1×100.00@20%`, `API calls 2×10.50@20%`, `Storage 1.5×4.00@20%` | subtotal `EUR 127.00`, tax `EUR 25.40`, total `EUR 152.40` | `weregild.billing/billing_tests.blood` → `billing full run EUR 20 percent VAT exact totals` |
| Billing reverse charge (customer `.FR`, `.IntraEuB2BReverseCharge`; lines 100.00 + 50.00) | subtotal `EUR 150.00`, tax `EUR 0.00`, total `EUR 150.00`; both normalized `vat_bps == 0` | `weregild.billing/billing_tests.blood` → `billing reverse charge customer pays zero tax` |
| Billing JPY: `Harness 2×500@10%` | subtotal `JPY 1000`, tax `JPY 100`, total `JPY 1100` | `weregild.billing/billing_tests.blood` → `billing JPY zero-decimal invoice keeps integer amounts` |
| Billing subscription only `1×100.00@20%` | subtotal `EUR 100.00`, tax `EUR 20.00`, total `EUR 120.00` | `weregild.billing/billing_tests.blood` → `billing empty usage with subscription only` |
| `billing.invoice_doc` line strings | `"Setup 1 x EUR 50.00 = EUR 50.00"`, `"Hosting 0.5 x EUR 20.00 = EUR 10.00"`; subtotal `EUR 60.00`, tax `EUR 12.00`, total `EUR 72.00` | `weregild.billing/billing_tests.blood` → `billing invoice_doc maps lines and exact totals` |

## 5. Proration and subscription examples

| Scenario | Exact expectation | Asserted by |
|---|---|---|
| `prorate(EUR 28.00, 7, 28)`, `(30.00, 10, 30)`, `(31.00, 7, 31)`, `(29.99, 10, 30)` | `EUR 7.00`, `EUR 10.00`, `EUR 7.00`, `EUR 10.00` | `weregild/subscription_tests.blood` → `r3 prorate 28 30 31 day periods are exact` |
| `prorate(EUR 365.00, 73, 365)`, `(366.00, 61, 366)`, `(1000.00, 1, 366)`, `(29.99, 100, 365)` | `EUR 73.00`, `EUR 61.00`, `EUR 2.73`, `EUR 8.22` | `weregild/subscription_tests.blood` → `r3 prorate 365 and 366 day leap periods are exact` |
| Full cycle `prorate(x, n, n)` for 28/30/31/365/366 | always `EUR 123.45` and exact `x` | `weregild/subscription_tests.blood` → `r3 prorate full cycle returns the exact full amount` |
| Zero kept days | `EUR 0.00`; JPY variant `JPY 0` | `weregild/subscription_tests.blood` → `r3 prorate zero days is zero` |
| `change_plan(basic 10.00 → pro 30.00, 30-day cycle, day 10)` | credit `EUR 6.67`, charge `EUR 20.00`, net `EUR 13.33` | `weregild/subscription_tests.blood` → `r3 change plan upgrade has positive net and exact legs` |
| Downgrade `pro 30.00 → basic 10.00`, day 10 | credit `EUR 20.00`, charge `EUR 6.67`, net `EUR -13.33` | `weregild/subscription_tests.blood` → `r3 change plan downgrade has negative net` |
| Change plan at cycle start / end | start `10.00 / 30.00 / 20.00`; end `0.00 / 0.00 / 0.00` | `weregild/subscription_tests.blood` → `r3 change plan at cycle start and end` |
| `cancel_at` pro 30.00 at day 10 / 30 / -5 | credit `20.00` / `0.00` / `30.00`; net `-20.00` / `0.00` / `30.00` at -5 | `weregild/subscription_tests.blood` → `r3 cancel_at credits unused days and zero at end` |
| Differing periods `36500/365` vs `36600/366` at day 266 | credit `EUR 100.00`, charge `EUR 100.00`, net `EUR 0.00` | `weregild/subscription_tests.blood` → `r3 change plan with differing period lengths` |
| Zero-decimal / three-decimal proration | `JPY 1500 × 10/30 = JPY 500`; `KWD 1.000 × 1/3 = KWD 0.333` | `weregild/subscription_tests.blood` → `r3 prorate honours zero-decimal and three-decimal currencies` |
| `prorate(100.00, 0/1/29, 30)` | `0.00` / `3.33` / `96.67` | `weregild/subscription_edge_tests.blood` → `h5 subscription prorate full zero one and one-less day` |
| Change plan at start / mid (115 of 100..130) / last day / end | start `10/30/20`; mid `5/15/10`; last `0.33/1.00/0.67`; end `0/0/0` | `weregild/subscription_edge_tests.blood` → `h5 subscription change plan at start mid and end` |
| Cancel at start / mid / last day / end | start credit `30.00` net `-30.00`; mid `15.00 / -15.00`; last `1.00 / -1.00`; end `0` | `weregild/subscription_edge_tests.blood` → `h5 subscription cancel at start full credit and end zero` |
| JPY/KWD cancel and change | JPY cancel credit `500` net `-500`, upgrade `500 / 1000 / 500`; KWD cancel credit `0.667` net `-0.667`, upgrade `0.667 / 2.000 / 1.333` | `weregild/subscription_edge_tests.blood` → `h5 subscription JPY and KWD proration` |
| Change plan invoice (basic 100.00 → pro 60.00 at day 10) | credit `66.67`, charge `40.00`, net `-26.67`; invoice subtotal `-26.67`, tax `0.00`, total `-26.67` | `weregild/integration_tests.blood` → `h2x change plan proration credit and charge feed one invoice` |

`prorate(amount, total, total)` exactness, bounds `0 <= prorate <= amount`, and monotonicity
are additionally discharged over small domains in `weregild/subscription_tests.blood` →
`r3 complementary halves sum to the whole within one minor unit` (difference at most 1 minor
unit) and `weregild.model/model_tests.blood` → `WER-12 proration exhaustive differential and
bounds`.

## 6. Usage tier examples

Plans used below:

- graduated: `up_to 10 @ 0.10`, `up_to 20 @ 0.05`, `None @ 0.02` (metric `api_calls`)
- volume: `up_to 10 @ 0.10`, `up_to 100 @ 0.05`, `None @ 0.02`

| Scenario | Exact expectation | Asserted by |
|---|---|---|
| Graduated, qty 25 | lines `EUR 1.00`, `EUR 0.50`, `EUR 0.10`; total `EUR 1.60` | `weregild/usage_tests.blood` → `usage graduated pricing across three tiers is exact to the cent` |
| Graduated at edges 10 / 20 | 10 → 1 line `EUR 1.00`; 20 → 2 lines `EUR 1.00`, `EUR 0.50`; sum `EUR 1.50` | `weregild/usage_tests.blood` → `usage graduated pricing stops at exact tier edge` |
| Volume qty 25 / 10 / 100.01 | `EUR 1.25` / `EUR 1.00` / `EUR 2.00` (one line each) | `weregild/usage_tests.blood` → `usage volume pricing charges whole quantity at one tier` |
| Graduated at edges 10 / 20 / 30 / 20.01 | 30 → `1.00`, `0.50`, `0.20`; 20.01 → third line `EUR 0.00` | `weregild/usage_edge_tests.blood` → `h5 usage quantity exactly at each tier boundary` |
| Large quantities × `0.01` | `1234567890123` → `EUR 12345678901.23`; `1000000000` → `EUR 10000000.00` | `weregild/usage_edge_tests.blood` → `h5 usage very large quantities stay exact` |
| Decimal quantity `1.234567890123456789` × `0.10` | `EUR 0.12` (single rounding) | `weregild/usage_edge_tests.blood` → `h5 usage decimal quantities with many digits round once` |
| Zero-priced middle tier, qty 25 | lines `EUR 1.00`, `EUR 0.00`, `EUR 0.25`; sum `EUR 1.25` | `weregild/usage_edge_tests.blood` → `h5 usage graduated zero priced tier is free` |
| Single-tier volume (`0.05`, unbounded; finite cap 100) | qty 20 → `EUR 1.00`; at cap 100 → `EUR 5.00`; beyond 200 → `EUR 10.00` | `weregild/usage_edge_tests.blood` → `h5 usage volume mode with a single tier` |
| Half-open charge window (`p-1 5.00@100`, `p-2 7.00@200`, graduated) | `charge_total(..., 200) == EUR 0.50`; `charge_total(..., 201) == EUR 1.10` | `weregild/usage_tests.blood` → `usage charge uses half-open window ending at period end` |
| Rollup duplicates (`u-1` twice `12.00`, `u-2 8.00`, `u-3 5.00`, `u-5 7.00`, window `[0,1000)`) | quantity `"25.00"`, lines `EUR 1.00`, `EUR 0.50`, `EUR 0.10`, total `EUR 1.60` | `weregild/usage_tests.blood` → `usage rollup aggregates duplicates once over a window` |
| Ledger totals per metric | `api_calls` `"8.00"`, `storage` `"9.99"`, unknown `0` | `weregild/usage_tests.blood` → `usage ledger totals exact decimals per metric` |
| Half-open windows `[100,200)` / `[200,300)` / `[0,100)` | `"3.75"` / `"4.00"` / `0` | `weregild/usage_tests.blood` → `usage total_between is half-open` |
| Empty ledger / zero quantity | 0 lines, `charge_total == EUR 0.00`, rollup total `EUR 0.00`; zero quantity → 0 lines | `weregild/usage_tests.blood` → `usage empty ledger charges nothing`; `usage zero quantity rates to no lines` |
| 500 events × `1.25` | total `"625.00"`, half-window `"312.50"` | `weregild/usage_edge_tests.blood` → `h5 usage five hundred events total stable` |

## 7. FX conversion goldens

Reference table date: `weregild.fx.REFERENCE_DATE == "2026-12-24"` and `EUR.per_eur == 1`
(`weregild/fx_tests.blood` → `fx table covers ecb currencies and date`).

| Conversion (HalfEven) | Exact expectation | Asserted by |
|---|---|---|
| EUR `100.00` → USD / GBP / CHF / JPY / SEK / HUF / BGN | `USD 108.23`, `GBP 84.12`, `CHF 93.85`, `JPY 16050`, `SEK 1148.20`, `HUF 40015.00`, `BGN 195.58` | `weregild/fx_tests.blood` → `fx eur to usd gbp chf jpy golden` |
| EUR `100.00` → KWD; USD `100.00` → JPY / KWD / EUR | `KWD 33.100`; `JPY 14830`; `KWD 30.583`; `EUR 92.40` | `weregild/fx_tests.blood` → `fx jpy rounds to zero decimals and kwd to three` |
| EUR `100.00` → GBP directly and via USD | both `GBP 84.12` (difference <= 1 minor unit) | `weregild/fx_tests.blood` → `fx cross rate consistency` |
| EUR `123.45` → USD → EUR | USD `133.61`, back `EUR 123.45` (difference <= 1 minor unit) | `weregild/fx_tests.blood` → `fx inverse round trip within one minor unit` |
| EUR identity `to_target(EUR 123.45 → EUR)` | exact equality | `weregild/fx_tests.blood` → `fx eur identity is exact` |
| Invoice total `EUR 120.00` → USD | `USD 129.88` | `weregild/integration_tests.blood` → `h2x fx conversion of invoice total to USD has exact golden` |
| Unknown code | `FxTable.lookup("XXX" / "usd" / "") is .None`; converting via absent marker fails `std.Malformed` | `weregild/fx_tests.blood` → `fx unknown currency returns none`; `fx unknown marker currency fails malformed` |
| All 14 currencies round-trip | within 1 minor unit of the origin | `weregild/fx_edge_tests.blood` → `h5 fx all fourteen currencies round trip within one minor unit` |

## 8. Locale formatting outputs

Locale data ships for `en`, `fr`, `ru`, `ja`, `ar`.

| Input | Exact output | Asserted by |
|---|---|---|
| EUR `1234.56`, `en` | `"EUR1,234.56"` | `weregild/fx_tests.blood` → `format en currency style` |
| USD `1234.56`, `en` | `"USD1,234.56"` | same test |
| JPY `1234`, `en`; KWD `1.234`, `en` | `"JPY1,234"`; `"KWD1.234"` | same test |
| USD `-1234.56`, `en` | `"-USD1,234.56"` | same test |
| EUR `1234.56`, `fr` | `"1\u{202f}234,56\u{a0}EUR"` | `weregild/fx_tests.blood` → `format fr currency style` |
| USD `1234.56`, `fr`; EUR `0`, `fr` | `"1\u{202f}234,56\u{a0}USD"`; `"0,00\u{a0}EUR"` | same test |
| EUR `1234.56`, `ru`; JPY `1234`, `ja` | `"1\u{a0}234,56\u{a0}EUR"`; `"JPY1,234"` | `weregild/fx_tests.blood` → `format ru and ja currency style` |
| EUR `1234.56`, `en` / `fr` / `ru` / `ja` / `ar` | `"EUR1,234.56"`, `"1\u{202f}234,56\u{a0}EUR"`, `"1\u{a0}234,56\u{a0}EUR"`, `"EUR1,234.56"`, `"\u{200f}١٬٢٣٤٫٥٦\u{a0}EUR"` | `weregild/fx_edge_tests.blood` → `h5 format all supported locales positive` |
| Zero EUR across `en/fr/ru/ja/ar` | `"EUR0.00"`, `"0,00\u{a0}EUR"`, `"0,00\u{a0}EUR"`, `"EUR0.00"`, `"\u{200f}٠٫٠٠\u{a0}EUR"` | `weregild/fx_edge_tests.blood` → `h5 format all supported locales zero and negative` |
| Negative `-0.05` EUR across `en/fr/ru/ja/ar` | `"-EUR0.05"`, `"-0,05\u{a0}EUR"`, `"-0,05\u{a0}EUR"`, `"-EUR0.05"`, `"\u{61c}-\u{200f}٠٫٠٥\u{a0}EUR"` | same test |
| Unknown tags (`"e"`, `""`, `"not a locale!"`, `"en_US"`, `"en--US"`, `"123"`, long tag) | fall back to canonical `Money.format`: `"USD 1234.56"` | `weregild/fx_tests.blood` → `format unknown locale falls back to money format`; `weregild/fx_edge_tests.blood` → `h5 format unknown tags fall back to canonical format` |
| Negative fallback | `"USD -1234.56"` | same tests |
| `format_money_fallback` on USD `1234.56` / EUR `-0.05` | `"USD 1234.56"` / `"EUR -0.05"` | `weregild/fx_tests.blood` → `format unknown locale falls back to money format`, `format zero and negative amounts` |
| Valid regional tags (`en-US`, `fr-FR`) on EUR `1234.56` | `"EUR1,234.56"`, `"1\u{202f}234,56\u{a0}EUR"` | `weregild/format_tests.blood` → `format WER-21 valid en-US and fr-FR tags use glotte currency style` |
| Adversarial tags (`""`, `"  "`, `"!!"`, 200 `x`s, `"en_US"`, `"en--US"`, `"123"`, `"not a locale!"`, `"de_DE"`) | all fall back to `"USD 1234.56"` (= `Money.format`) | `weregild/format_tests.blood` → `format WER-21 adversarial tags fall back without trapping` |
| Fallback across scales | EUR `"EUR 1234.56"`, USD `"USD -1234.56"`, JPY `"JPY 1234"`, KWD `"KWD 1.234"`; equals `Money.format` | `weregild/format_tests.blood` → `format WER-21 fallback matches canonical Money.format across currencies and scales` |
| Adversarial tags across minor-unit scales | long/empty/`"  "`/`"!!"` tags fall back to `"EUR 1234.56"`, `"JPY 1234"`, `"KWD 1.234"` | `weregild/format_tests.blood` → `format WER-21 adversarial tags fall back on every minor-unit scale` |

## 9. Wire JSON goldens

All strings are exact compact RFC 8259 JSON (field order fixed).

| Value | Exact encoded string | Asserted by |
|---|---|---|
| EUR `12.34` | `{"schema":1,"currency":"EUR","amount":"12.34"}` | `weregild/wire_tests.blood` → `wire money golden encodings` |
| JPY `1500` | `{"schema":1,"currency":"JPY","amount":"1500"}` | same test |
| KWD `1.234` | `{"schema":1,"currency":"KWD","amount":"1.234"}` | same test |
| EUR `-0.05` | `{"schema":1,"currency":"EUR","amount":"-0.05"}` | same test |
| EUR `0.00` | `{"schema":1,"currency":"EUR","amount":"0.00"}` | same test |
| Line item `Widget`, qty `2.5`, unit `EUR 10.00`, bps `2000` | `{"schema":1,"description":"Widget","quantity":"2.5","unit_price":{"schema":1,"currency":"EUR","amount":"10.00"},"vat_bps":2000}` | `weregild/wire_tests.blood` → `wire line item golden and round-trip` |
| Totals `12.34 / 2.47 / 14.81` | `{"schema":1,"currency":"EUR","subtotal":"12.34","tax":"2.47","total":"14.81"}` | `weregild/wire_tests.blood` → `wire totals golden and round-trip` |
| Draft invoice `INV-000001` with the Widget line | `{"schema":1,"number":"INV-000001","status":"Draft","currency":"EUR","lines":[{"schema":1,"description":"Widget","quantity":"2.5","unit_price":{"schema":1,"currency":"EUR","amount":"10.00"},"vat_bps":2000}]}` | `weregild/wire_tests.blood` → `wire invoice draft golden and round-trip` |
| Usage event `evt-1`, `api_calls`, `3.50`, at `1700000000` | `{"schema":1,"id":"evt-1","metric":"api_calls","quantity":"3.50","at":1700000000}` | `weregild/wire_tests.blood` → `wire usage event golden and round-trip` |
| Audit entry seq `7` with digests `ab…ab`, `cd…cd`, `ef…ef` | `{"schema":1,"seq":7,"prev":"abababababababababababababababababababababababababababababababab","hash":"cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd","payload_hash":"efefefefefefefefefefefefefefefefefefefefefefefefefefefefefefefef"}` | `weregild/wire_tests.blood` → `wire audit entry golden and round-trip` |
| Amount `"12.3"` into EUR | accepted, pads to `EUR 12.30` | `weregild/wire_tests.blood` → `wire money decode scale validation is exact` |
| Amount `"1.234"` into EUR / `"1.5"` into JPY | fails `decimal.Inexact` (never rounded) | same test |
| Currency mismatch / unknown status | `WireError.CurrencyMismatch` / `WireError.InvalidStatus` | `weregild/wire_tests.blood` → `wire money decode refuses wrong or unknown currency`; `wire invoice decode refuses unknown status and currency mismatch` |
| Malformed JSON inputs (empty, `{`, `[]`, missing field, bare number, trailing text) | `std.json.Bad` | `weregild/wire_tests.blood` → `wire money decode invalid json fails std.json.Bad` |
| Missing, non-integer (`"1"`) or unknown (`0`, `-1`, `2`) `schema` on any wire codec | `std.Malformed` | `weregild/wire_tests.blood` → `wire decode refuses a missing non-integer or unknown schema on every codec`; `weregild/credit_wire_tests.blood` → `wire credit codecs refuse a missing non-integer or unknown schema` |
| Invalid digest hex (`"zz"`, `"00"`) | `merkle.Error.InvalidHex` | `weregild/wire_tests.blood` → `wire audit entry round-trips a real chain link` |
| Escaping | encoded strings contain `\"`, `\\`, `\n`, `\t` and round-trip back to the original text | `weregild/wire_tests.blood` → `wire strings with quotes backslashes unicode escape and round-trip` |
| Duplicate / unknown JSON fields | refused as a declared decode error (`deny_unknown_fields`); no silent field drop | `weregild/wire_adversarial_tests.blood` → `wire adversarial duplicate keys and unknown fields in invoice payloads fail` |
| Large / special payloads | 10000-character description round-trips; unicode escapes decode (`"café 日"`); JSON specials in descriptions round-trip exactly | `weregild/wire_adversarial_tests.blood` → `wire adversarial huge description round-trips exactly`, `wire adversarial unicode escapes decode and invalid escapes fail`, `wire adversarial descriptions with JSON specials round-trip exactly` |

## 10. PDF and parse checks

### PDF structure and text

| Check | Exact expectation | Asserted by |
|---|---|---|
| `text_page(["Hello","World"])` | starts `%PDF-1.7`, ends `%%EOF`, contains `xref`, `trailer`, `startxref` | `weregild.pdf/pdf_tests.blood` → `pdf text_page emits a pdf 1.7 header and %%EOF` |
| `text_page(["Invoice INV-7","Total 12.34"])` | `check_doc` pages `1`, version `1.7`; extracted text contains both lines | `weregild.pdf/pdf_tests.blood` → `pdf text_page round-trips through parse check and text extraction` |
| Sample invoice render | raw contains `INV-2026-001`, `172.80`; text contains `INV-2026-001`, `172.80`, `Acme Ltd`, `Globex SA`, `Subtotal: 144.00`, `Tax: 28.80` | `weregild.pdf/pdf_tests.blood` → `pdf render_invoice is a valid document with number and total` |
| Sample invoice page | `summary.pages == 1`, page has `/MediaBox` and `/Resources` | `weregild.pdf/pdf_tests.blood` → `pdf render_invoice passes check_doc with one A4 page` |
| `escape_pdf_text("a(b)c\\d")` | `"a\\(b\\)c\\\\d"`; `"plain text"` unchanged | `weregild.pdf/pdf_tests.blood` → `pdf escape escapes backslash and parentheses` |
| `escape_pdf_text("a\nb\rc\td")` | `"a\\nb\\rc\\td"` (no raw newline remains); `escape_pdf_text("x(y)\\z") == "x\\(y\\)\\\\z"` | `weregild.pdf/pdf_edge_tests.blood` → `pdf edge newline cr and tab are escaped in literal strings` |
| Newline/tab in `text_page` | extracted text restores `first (net)`, `second\unit`, `line\nbreak`; `"A\tB\rC\nD"` round-trips | same test; `pdf edge lexical escapes decode back to original control characters` |
| UTF-8 and emoji in `text_page` | extracted text contains `Café 10.00 €`, `naïve résumé — 日本語`, `emoji 🔒 ok` | `weregild.pdf/pdf_edge_tests.blood` → `pdf edge non ascii utf8 text stays valid and round trips` |
| Empty lines list | valid one-page PDF, extracted text length `<= 2`; empty invoice still extracts `INV-EMPTY` and `Total: 0.00` | `weregild.pdf/pdf_edge_tests.blood` → `pdf edge empty lines list still yields a valid one page document` |
| 120 lines / 250 lines | valid one page; extracted text contains `line 0`, `line 61`, `line 119` / `row-0`, `row-249` | `weregild.pdf/pdf_edge_tests.blood` → `pdf edge 120 lines keep exact xref offsets and one page`; `pdf edge 250 lines still parse via check_doc` |
| Very long line (4000 `L`) | valid one page and round-trips | `weregild.pdf/pdf_edge_tests.blood` → `pdf edge very long line round trips without breaking the structure` |
| Determinism | two renders of the same input are byte-identical (invoice, text page, empty page) | `weregild.pdf/pdf_tests.blood` → `pdf output is deterministic across identical inputs`; `weregild.pdf/pdf_edge_tests.blood` → `pdf edge repeated renders of edge inputs are byte identical` |
| Special characters in `text_page` | `"Price (net) 10\unit"` survives parse and extraction | `weregild.pdf/pdf_tests.blood` → `pdf special characters survive escaping and parsing` |

### Pagination and layout

| Check | Exact expectation | Asserted by |
|---|---|---|
| `page_count_for_rows` | `0 → 1`, `1 → 1`, `32 → 1`, `33 → 2`, `60 → 2`, `140 → 5`; `text_width("abc",10) == 21` | `weregild.pdf/pdf_layout_tests.blood` → `pdf layout page capacity math` |
| 5-line invoice | one page; text contains `Item line 0`, `Item line 4`, `Page 1 of 1`, `Invoice: INV-LAYOUT`, `Seller: Acme Ltd`, `Buyer: Globex SA`, `Subtotal: 144.00`, `Tax: 28.80`, `Total: 172.80` | `weregild.pdf/pdf_layout_tests.blood` → `pdf layout five lines fit on one page` |
| 60-line invoice | 2 pages; page 1 has lines 0–31, `Page 1 of 2`, no `Subtotal:`/`Total:`; page 2 has lines 32–59, `(continued)`, totals and `Page 2 of 2` | `weregild.pdf/pdf_layout_tests.blood` → `pdf layout sixty lines paginate to two pages with totals on the last` |
| 140-line invoice | 5 pages; page 4 has lines 96–127 and no `Total:`; page 5 has lines 128–139, `Total: 172.80`, `Page 5 of 5` | `weregild.pdf/pdf_layout_tests.blood` → `pdf layout 140 lines paginate to five pages` |
| Item table | headers `Description`, `Qty`, `Unit Price`, `Amount`; descriptions `Consulting`, `Support`, `Hosting`; values `EUR 120.00`, `EUR 60.00`, `EUR 20.00`; totals `300.00 / 60.00 / 360.00`; `Page 1 of 1` | `weregild.pdf/pdf_layout_tests.blood` → `pdf layout item table renders columns descriptions and amounts` |
| Header/date/footer on every page | page 1 has `INVOICE`, `Invoice: INV-HEAD`, `Date: 2026-12-28`, seller, buyer, currency, footer; page 2 has `Invoice INV-HEAD (continued)`, footer, `Page 2 of 2`, and no `Date:` | `weregild.pdf/pdf_layout_tests.blood` → `pdf layout header date and footer appear on every page` |
| Empty invoice layout | one valid page with `Subtotal: 0.00`, `Tax: 0.00`, `Total: 0.00` | `weregild.pdf/pdf_layout_tests.blood` → `pdf layout empty lines produce one valid page with totals` |
| Clip | 100 `x` clipped to 31 chars (starts `xxxxxxxx`, ends `...`); `clip_text("short",31) == "short"`; 100 `1`s clipped to 17 chars | `weregild.pdf/pdf_layout_tests.blood` → `pdf layout long description is clipped to the column width` |
| Special characters / UTF-8 table | extracted text contains `Consulting (120.00) \ net`, `Café €`, `Tab\there\nline` | `weregild.pdf/pdf_layout_tests.blood` → `pdf layout special characters and utf8 round trip through the table` |
| JPY/KWD/negative amounts | text contains `JPY 120000`, `KWD 12.345`, `-EUR 12.34`; totals `Subtotal: JPY 120000`, `Tax: KWD 12.345`, `Total: -EUR 12.34` | `weregild.pdf/pdf_layout_tests.blood` → `pdf layout renders jpy kwd and negative amounts` |
| Page tree / xref structure | 1 page: `/Kids [3 0 R] /Count 1`, `xref\n0 6\n`, `5 0 obj\n<< /Type /Font`, `/Size 6`; 2 pages: `/Kids [3 0 R 5 0 R] /Count 2`, `xref\n0 8\n`, `7 0 obj\n<< /Type /Font`, `/Size 8`, `/Contents 4 0 R`, `/Contents 6 0 R` | `weregild.pdf/pdf_layout_tests.blood` → `pdf layout xref and page tree structure match page count` |
| Exhaustive layout domain | 8 row counts × 3 description lengths × 5 amount shapes = 120 documents, every one valid, deterministic, exact page count and totals in text | `weregild.pdf/pdf_validation_tests.blood` → `pdf WER-16 exhaustive layout translation validation` |
| 1000-line invoice | `page_count_for_rows(1000) == 32`; 32 pages; text contains `Page 1 of 32`, `Page 32 of 32`, `Row 0 consulting services`, `Row 999 consulting services`, `Total: 1200.00`; byte-deterministic | `weregild.pdf/pdf_adversarial_tests.blood` → `pdf adversarial 1000-line invoice paginates and parses` |
| Maximum-size fields | a 10000-`Z` description clips to 31 chars ending in `...`; fields of 500 chars render a valid 1-page PDF with extracted text under 20000 bytes | `weregild.pdf/pdf_adversarial_tests.blood` → `pdf adversarial maximum-size descriptions clip without trapping` |
| Multi-page numbering (65 rows, JPY shape) | text contains `Page 1 of 3`, `Page 2 of 3`, `Page 3 of 3`, `Total: 1100` | `weregild.pdf/pdf_validation_tests.blood` → `pdf WER-16 multi page document numbers every page and carries the total once` |

### Parse checks

| Input | Exact expectation | Asserted by |
|---|---|---|
| `Money.parse("12.34", EUR)` | minor `1234`; formats `EUR 12.34` | `weregild/money_tests.blood` → `money from_major and parse` |
| `Money.parse("1500", JPY)` | `JPY 1500`, `minor_units == 0` | same test |
| `Money.parse("1.234", KWD)` | `KWD 1.234` | same test |
| `Money.parse("1.234", EUR)` | fails `decimal.Inexact` | `weregild/money_tests.blood` → `money parse refuses sub-minor digits` |
| `Money.parse("abc" / "" / "." / "-", EUR)` | fails `std.Malformed` | same test; `weregild/money_edge_tests.blood` → `edge parse empty and dot are malformed` |
| `Money.parse("1e3" / "1e-2" / "12.3400", EUR)` | `EUR 1000.00`, `EUR 0.01`, `EUR 12.34`; `"1e-3"` fails `decimal.Inexact` | `weregild/money_edge_tests.blood` → `edge parse scientific notation` |
| Tiny sub-minor inputs | `"0.0000000000000000000000000000001"` and `"1e-29"` fail `decimal.Inexact` | `weregild/money_edge_tests.blood` → `edge parse refuses tiny sub-minor values without rounding` |
| All 27 currency markers | `from_minor(12345)` formats with the marker's exact minor-unit digits | `weregild/money_edge_tests.blood` → `edge all 27 currency markers round-trip with minor units` |
| i64 extremes | `EUR -92233720368547758.08` and `EUR 92233720368547758.07` | `weregild/money_edge_tests.blood` → `edge i64 min and max from_minor round-trip through minor` |
| Parse round-trip or declared failure | accepted input re-parses exactly; refused input fails one of the declared errors | `weregild.model/model_tests.blood` → `WER-08 bounded exhaustive parse round-trips or fails a declared error`; `weregild/fuzz_tests.blood` → `fuzz money parse round-trips or fails cleanly` |

## 11. Billing, store and audit goldens

| Check | Exact expectation | Asserted by |
|---|---|---|
| Billing audit payloads | `"invoice INV-AUDIT-001 created"` and `"invoice INV-AUDIT-001 issued EUR 120.00"` | `weregild.billing/billing_tests.blood` → `billing audit log verifies and records one entry per transition` |
| Billing PDF | starts `%PDF-1.7`, ends `%%EOF`, contains `INV-PDF-001` and `Buyer: Acme SA`, `check_doc` pages 1 at version 1.7 | `weregild.billing/billing_tests.blood` → `billing PDF starts with PDF-1.7 header and parses with pkg/pdf` |
| Derived billing key | `"billing:Acme SA:19723:19753"` | `weregild.billing/billing_tests.blood` → `billing default key derives from customer and period and replays` |
| Billing replay | `Outcome.Replayed`, same invoice number/totals, `second.pdf == first.pdf`, same audit digest, `applied_count == 1` | `weregild.billing/billing_tests.blood` → `billing replay returns same invoice totals and identical PDF bytes` |
| Store document header | `WEREGILD-STORE<TAB>1` followed by `@invoice` / `@events` / `@audit` sections | `docs/STORE.md`; round-trip tests in `weregild.store/store_tests.blood` |
| Store round trips | EUR/JPY/KWD invoice fields, events, audit entries and payloads survive save/load; bytes are deterministic; `load_invoice` with mismatched currency fails `std.Malformed` | `weregild.store/store_tests.blood` → `store invoice round trip EUR/JPY/KWD`, `store events round trip`, `store audit append then load and re-verify chain`, `store saved bytes are deterministic`, `store currency mismatch on load fails Malformed` |
| Store escaping | quotes, backslashes, tabs, newlines, CR, UTF-8 survive round trip | `weregild.store/store_tests.blood` → `store unicode quotes and control chars survive escaping` |
| Store atomicity (WER-26) | failed save leaves previous file byte-for-byte intact; no temp leftovers; stale temps ignored; interrupted append keeps chain verifying | `weregild.store/store_tests.blood` → `store WER-26 ...` tests (7) |
| Audit empty log | `verify()` true, `len == 0`, `entry/head/root/proof` none, `digest_hex().len() == 64` | `weregild/audit_tests.blood` → `audit empty log verifies and has no head entry or root` |
| Audit chain | `e0.prev == merkle.Digest.zero()`, `e[i].prev == e[i-1].hash`, `seq` increments; tampering payload/seq/hash/dropping an entry breaks `verify_chain` | `weregild/audit_tests.blood` → `audit append links each entry to the previous hash`, `audit flipped payload byte breaks verify`, `audit flipped seq breaks verify`, `audit flipped entry hash breaks verify`, `audit dropped middle entry breaks verify` |
| Audit inclusion | `verify_inclusion(1, proof, head)` true; indices 0 and 2 false | `weregild/audit_tests.blood` → `audit inclusion proof verifies and rejects a wrong index` |
| Audit digest | 64 lowercase hex chars, deterministic for identical logs, differs across logs | `weregild/audit_tests.blood` → `audit hex is 64 lowercase chars and deterministic across identical logs` |
| Typed invoice chain | `Draft` -> `Issued` -> `Paid`; void from `Draft` or `Issued`; totals match the runtime invoice (`EUR 120.00` for `1×100.00@20%`) | `weregild/typed_invoice_tests.blood` → `typed invoice legal chain draft issued paid`, `typed invoice totals equal runtime invoice totals`, `typed invoice void from draft`, `typed invoice void from issued preserves totals` |
| Typed invoice refusals | empty Draft issue -> `EmptyInvoice`; empty number -> `MissingNumber`; draft stays usable; draft/issued are the only `Voidable` markers | `weregild/typed_invoice_tests.blood` → `typed invoice issue refuses empty draft and draft remains usable`, `typed invoice issue refuses empty number`, `typed invoice voidable markers classify draft and issued only` |
| One-shot key | `apply_once` consumes the key; a fresh token with the same text replays without mutation; a failed command records nothing; `OneShotKey.value` / `into_key` preserve `"os-0004"` / `"os-0005"` | `weregild/typed_invoice_tests.blood` → `one shot key applies once and consumes the token`, `one shot key fresh token with same text replays without mutation`, `one shot key failed command records nothing and text stays reusable`, `one shot key value and into_key preserve text` |
| VAT table invariants | every row passes `row_valid` and agrees with `code_of`; 27 unique codes/countries; rates in range and ordered; `row_for` matches every member state; every row/category maps to the table rate | `weregild/vat_tables_tests.blood` → `vat table WER-11 ...` tests (6) |
| Billing adversarial replay | same-key replay returns the recorded invoice (`EUR 100.00 / 20.00 / 120.00`) and byte-identical PDF; 120-line run totals `EUR 120.00 / 24.00 / 144.00` and 4 PDF pages; audit payloads `invoice INV-ADV-AUDIT created` / `invoice INV-ADV-AUDIT issued EUR 120.00` | `weregild.billing/billing_adversarial_tests.blood` → `billing adversarial replay with a different request returns the recorded invoice`, `billing adversarial many lines conserve totals and paginate the PDF`, `billing adversarial replay verifies audit and keeps PDF bytes identical` |

## 12. Structural and differential gates

- Reference-model differentials are not string goldens but bounded exhaustive gates:
  `weregild.model/model_tests.blood` covers rounding, tax, allocation, invoice conservation,
  VAT table, proration, FX, commutativity/associativity (WER-27), usage tiers/windows and
  cycle geometry/status transitions. Their artifacts live under `proof/`.
- Invoice lifecycle transitions and idempotency are exhaustively tabulated in
  `weregild/invoice_edge_tests.blood` → `h2i state machine exhaustive table every state
  command pair` and `h2i state machine error variants for every refused pair`, and modelled
  in `weregild/fsm_model_tests.blood` (WER-02/WER-04).
- The all-tests INV-id gate (`weregild.gates` `--inv-map`) is expected to report
  `INV-id gate: OK (<n> tests scanned)` with `missing INV-id: 0`; `proof/INV_MAP.md` is the
  last checked-in map snapshot, regenerated with `--inv-map --map`.
- The API-coverage gate (`blood run weregild.gates.main -- --api-coverage weregild`) is
  expected to report `API coverage gate: OK (224/224 public functions mapped, 224 entries,
  0 uncovered, 0 stale)`; the mapping is `proof/API_COVERAGE.md`.
- The trap-audit gate (`blood run weregild.gates.main -- --trap-audit`) is expected to
  report `trap audit gate: OK (250 sites, 250 allowlisted, 0 unreviewed, 0 stale)`; the
  allowlist is `proof/trap_allowlist.txt` and the methodology is `docs/TRAP_AUDIT.md`.
- The SMT proof runner (`sh proof/smt/run.sh`) is expected to end `files=40 checks=269
  failed=0` on the current tree (the W10 registry set and the later lane additions,
  including `wer28_anchor.smt2`, `wer38_fee_split.smt2` and the n = 5..9 allocation files),
  every obligation `unsat` under Z3 `5.5.0 - 64 bit`; the machine-readable results and
  per-file assumptions are in `docs/SMT_PROOFS.md` and `proof/z3_proofs.json`.

## 13. Wave 9–10 additions (financial edge, adversarial edge, scaling, SMT)

### Rounding ties and single rounding (`weregild/financial_edge_tests.blood`, 17 tests)

Rounding-mode order in the vectors below is `[HalfEven, HalfAwayFromZero, HalfTowardZero,
TowardZero, AwayFromZero, Ceiling, Floor]`.

| Golden | Exact expectation | Asserted by |
|---|---|---|
| EUR `from_decimal` half-cent ties | `1.005` → minor `[100,101,100,100,101,101,100]`; `1.015` → `[102,102,101,101,102,102,101]`; `-1.005` → `[-100,-101,-100,-100,-101,-100,-101]`; `-1.015` → `[-102,-102,-101,-101,-102,-101,-102]` | `weregild/financial_edge_tests.blood` → `q3 EUR half-cent ties across seven rounding modes` |
| JPY/KWD half-unit ties | JPY `1.5` → `[2,2,1,1,2,2,1]`; JPY `2.5` → `[2,3,2,2,3,3,2]`; KWD `1.2345` → `[1234,1235,1234,1234,1235,1235,1234]`; KWD `1.2355` → `[1236,1236,1235,1235,1236,1236,1235]` (negatives mirror) | `weregild/financial_edge_tests.blood` → `q3 JPY and KWD half-unit ties across seven rounding modes` |
| Multi-currency invoice totals | EUR `37.02 / 7.40 / 44.42`; USD `39.98 / 4.00 / 43.98`; JPY `3000 / 300 / 3300`; KWD `3.702 / 0.740 / 4.442` (subtotal / tax / total) | `weregild/financial_edge_tests.blood` → `q3 multi-currency invoices preserve minor-unit scales` |
| FX three-hop rounding | EUR `120.00` → USD `129.88` → JPY `19261` → EUR `120.01` | `weregild/financial_edge_tests.blood` → `q3 FX invoice total USD JPY EUR round trip within one minor unit` |
| Credit note cancels a sale | EUR `120.00` / `-120.00`; USD `110.00` / `-110.00`; JPY `1100` / `-1100`; KWD `5.923` / `-5.923` | `weregild/financial_edge_tests.blood` → `q3 credit note cancels a sale exactly in four currencies` |
| Mixed reverse charge | subtotal `EUR 150.00`, tax `EUR 20.00`, total `EUR 170.00`; domestic line tax `EUR 20.00` | `weregild/financial_edge_tests.blood` → `q3 mixed reverse charge and domestic lines conserve tax` |
| Zero and credit lines | subtotal `EUR 50.00`, tax `EUR 10.00`, total `EUR 60.00`; credit net `EUR -50.00`, tax `EUR -10.00` | `weregild/financial_edge_tests.blood` → `q3 zero-value and negative credit lines conserve invoice totals` |
| Calendar proration | days: Jan 31, leap Feb 29, Apr 30, common Feb 28, 2024 366, 2025 365; `prorate(EUR 100.00, 1, total)` minor `[323,345,333,357,27,27]`; last-day minor `[9677,9655,9667,9643,9973,9973]`; full period == `EUR 100.00` exactly | `weregild/financial_edge_tests.blood` → `q3 proration calendar month lengths leap day and year boundaries` |
| One-cent proration tie | `EUR 0.01` over 30 days: HalfEven is 0 for `kept <= 15` else 1; HalfAwayFromZero is 0 for `kept < 15` else 1; Floor is 0 except `kept == 30`; Ceiling is 0 only at `kept == 0` | `weregild/financial_edge_tests.blood` → `q3 one cent proration over 30 days rounds by policy` |
| Invalid proration days | `total == 0` → `std.DivByZero`; negative kept or negative total → `std.Malformed` | `weregild/financial_edge_tests.blood` → `q3 proration refuses invalid day counts and zero period` |

### 96-bit boundary, FX ties and scaling (`weregild/adversarial_edge_tests.blood`, 12 tests)

| Golden | Exact expectation | Asserted by |
|---|---|---|
| 96-bit decimal boundary | max EUR `792281625142643375935439503.35`, min `-792281625142643375935439503.35`; `max / 2` HalfEven `...751.68`, TowardZero/Floor `...751.67`; `min / 2` HalfEven `...751.68`, TowardZero `...751.67`, Floor `...751.68`, Ceiling `...751.67`; `min / -1` is the positive max | `weregild/adversarial_edge_tests.blood` → `adv 96-bit boundary add and sub overflow both signs`, `adv 96-bit boundary scale_by overflow both signs`, `adv 96-bit boundary mul overflow and ties both signs`, `adv 96-bit boundary div overflow and ties both signs` |
| 96-bit overflow | `±max` add/sub / scale_by / mul out of range → `std.Overflow`; `max / 0.5` and `max / 0.000001` overflow; `max / 0` → `std.DivByZero` | same four tests |
| KWD → JPY documented ties | `0.331 KWD` → JPY `160` (HalfEven, HalfTowardZero, TowardZero, Floor) / `161` (HalfAwayFromZero, AwayFromZero, Ceiling); negative tie `-160` / `-161`; `0.993 KWD` → `482` HalfEven; `1.655 KWD` → `802` HalfEven / `803` HalfAwayFromZero; `1.000 KWD` → `485` HalfEven, `484` Floor | `weregild/adversarial_edge_tests.blood` → `adv FX KWD to JPY half ties documented golden` |
| JPY → KWD documented parity | `1 JPY` → `KWD 0.002`; `160 JPY` → `KWD 0.330`; `1000 JPY` → `KWD 2.062`; `313 JPY` → `KWD 0.646` HalfEven, `0.645` TowardZero/Floor; two-leg `0.331 KWD -> 160 JPY -> 0.330 KWD`; no exact half tie for `1..500 JPY` | `weregild/adversarial_edge_tests.blood` → `adv FX JPY to KWD parity golden with no exact tie` |
| 1000-line invoice | `line_count == 1000`; subtotal `EUR 4617.50` (minor `461750`), tax `EUR 715.00` (`71500`), total `EUR 5332.50` (`533250`); independent per-line sum matches | `weregild/adversarial_edge_tests.blood` → `adv invoice with 1000 lines totals exact` |
| Wire 1000-line round trip | decoded invoice has `number == "INV-ADV-1000"`, status `Draft`, 1000 lines; `totals.total == EUR 5332.50` | `weregild/adversarial_edge_tests.blood` → `adv wire 1000-line invoice round trip exact` |
| Wire nesting / 1 MiB inputs | 1000-deep arrays/objects and `{...}` nesting rejected (declared error, no trap); 1 MiB garbage, 1 MiB amount digits and 1 MiB quantity rejected by a declared error; valid `EUR 12.34` still decodes | `weregild/adversarial_edge_tests.blood` → `adv wire deeply nested arrays rejected without trap`, `adv wire 1MiB strings rejected by declared error` |
| Proration spans | 366-day leap year exhaustive `kept = 0..=366` against an independent half-even integer oracle, monotone and bounded; 400-year `146097`-day span samples and full-period identity | `weregild/adversarial_edge_tests.blood` → `adv proration leap year 366 days exhaustive kept 0 to 366`, `adv proration 400-year 146097-day span` |

### Billing at scale and rounding ties (`weregild.billing`)

| Golden | Exact expectation | Asserted by |
|---|---|---|
| 50 mixed VAT lines | subtotal `EUR 50.50`, tax `EUR 5.50`, total `EUR 56.00`; per-line sums equal totals; audit verifies | `weregild.billing/billing_financial_tests.blood` → `billing q3 fifty mixed VAT lines exact totals` |
| Reverse charge vs domestic | domestic `EUR 150.00 / 20.00 / 170.00`; reverse charge `EUR 150.00 / 0.00 / 150.00` with `vat_bps == 0` and zero line tax | `weregild.billing/billing_financial_tests.blood` → `billing q3 reverse charge zeroes mixed rates in one invoice` |
| Zero/credit lines in a run | `EUR 50.00 / 10.00 / 60.00`; credit line net `EUR -50.00`, tax `EUR -10.00`; cancel-all run totals `EUR 0.00 / 0.00 / 0.00` | `weregild.billing/billing_financial_tests.blood` → `billing q3 zero-value line and negative credit line conserve totals` |
| EUR/JPY rounding ties | EUR subtotal `100.52`, tax `19.03`, total `119.55`; JPY subtotal `1605`, tax `160`, total `1765`; JPY line net `500`, half-yen tax line `10` | `weregild.billing/billing_financial_tests.blood` → `billing q3 EUR and JPY runs exact at rounding ties` |
| 200-line billing run | 200 lines of `2 x 10.50 @ 20%`; subtotal `EUR 4200.00`, tax `EUR 840.00`, total `EUR 5040.00`; 7 PDF pages (`Page 7 of 7`); 2 audit entries; same-key replay returns byte-identical PDF and totals | `weregild.billing/billing_edge_tests.blood` → `billing edge 200-line run conserves totals, verifies audit and replays bytes` |

### Scaling benchmarks and zero-allocation budgets

- `weregild.bench/bench_scaling.blood` now holds 13 scaling benchmarks: PDF at 1/32/64/128
  lines, wire encode/decode at 200 lines, store save/load of 200 events (MemFs), audit
  verification of 500 entries, `billing.run` with 50 usage lines (W9), and 1000-line
  invoice totals plus wire encode/decode at 1000 lines (W10). Budget keys
  `budget_ns_*_1000` are `173525` / `998813` / `2842029` ns; see `docs/PERF.md` for the
  measured medians and all budget verdicts.
- `weregild.bench/budget_tests.blood` (`@budget(max_heap_allocs: 0)`, WER-20) covers the
  W9 paths `Money.sub/neg/abs/div/parse/format`, `proration.prorate/change_plan`,
  `fx.to_target`, `Invoice.totals`, `pdf.text_width`, `pdf.page_count_for_rows` and the
  W10 paths `vat.rule_for`, `vat.code_of`, `LineItem.net/tax/gross`, `tax.breakdown`,
  `UsageEvent.new`, `FxTable.lookup` and `pdf.clip_text` (short fast path); all report zero
  heap allocations. `pdf.clip_text` on text that needs clipping allocates and is not
  budgeted.
- `weregild.bench/store_scale_tests.blood` (2 tests, WER-26/WER-13/WER-05) round-trips a
  500-event ledger and a 200-entry audit chain under `std.sys.MemFs`.

### SMT proof goldens (not string goldens)

`docs/SMT_PROOFS.md` records the `proof/smt/*.smt2` files: 20 files / 134 `(check-sat)`
obligations were recorded against `inv.toml` at W10 (WER-01/02/04/05/06/07/11/12/13/14/15/22/23/26/27),
the W11 T1 additions for WER-08/16/19/24 and `wer28_anchor.smt2` for WER-28 bring the
current tree to 40 files / 269 obligations; all obligations are `unsat` under Z3
`5.5.0 - 64 bit` and `sh proof/smt/run.sh` reproduces the counts. They are machine-checked
mathematical statements about encoded models, not runtime output.

## 14. Wave 11–13 additions (SMT, trap gate, external oracle, wire/store hardening)

### SMT and gate evidence

- `sh proof/smt/run.sh` ends `files=40 checks=269 failed=0`; every obligation is `unsat`
  under Z3 `5.5.0 - 64 bit` (`proof/smt/`, `docs/SMT_PROOFS.md`).
- Trap-audit gate: `trap audit gate: OK (250 sites, 250 allowlisted, 0 unreviewed, 0 stale)`.
- External oracle fixture: `fixtures/goldens.json` holds 52,116 entries (tax_on 18,018;
  tax_from_gross 18,018; prorate 8,085; allocate 198; fx 231), 0 failures, generated by
  `tools/gen_goldens.py` and recorded in `proof/oracle_diff.json` (`docs/ORACLE.md`).
  `weregild/oracle_tests.blood` asserts the fixture header counts match the declared
  counts and compares every entry against the kernels as `Money.format` strings.

### Wave 13 wire decoder bounds (`weregild/wire_adversarial_tests.blood`)

| Golden | Exact expectation | Asserted by |
|---|---|---|
| Oversized decoders | A payload of 4,194,305 bytes (one over `MAX_DECODE_BYTES = 4,194,304`) fails `std.Malformed` for `decode_money`, `decode_line_item`, `decode_totals`, `decode_invoice`, `decode_usage_event` and `decode_audit_entry` | `wire adversarial oversized payloads fail Malformed at the 4 MiB cap` |
| Under-cap payload | A valid line item with a 4,000,000-byte description still decodes (`description.len() == 4000000`); a 4,194,304-byte description is refused `std.Malformed` | `wire adversarial a payload under the 4 MiB cap still decodes` |
| Huge arrays / deep nesting | 100,000-element `lines`/unknown-field arrays and 20,000-deep nested arrays/objects are rejected by a declared error without trapping | `wire adversarial 100k-element arrays fail a declared error without trapping`, `wire adversarial deep nesting is rejected without trapping` |

### Wave 13 store bounds (`weregild.store/store_adversarial_tests.blood`)

| Golden | Exact expectation | Asserted by |
|---|---|---|
| Huge declared counts | `LINES`/`COUNT` set to `18446744073709551615` fail `std.Malformed` in `load_invoice`, `load_events`, `load_audit` and `verify_audit_file` without overflow | `store adversarial huge declared counts fail Malformed without overflow` |
| Oversized fields / lines / documents | A 140,000-byte line, a 70,000-byte saved description, a 17,000,000-byte document and an out-of-range `vat_bps` (`4294967296`) fail `std.Malformed`; a failed save leaves the target bytes unchanged and leaves 0 temp files | `store adversarial oversized fields lines and documents fail Malformed` |
| Atomic overwrite | Repeated overwrites never leave a torn file; paths with spaces and UTF-8 round-trip; reading a directory path fails cleanly with `std.sys.IoError`; unrelated sibling files are never deleted | `store adversarial repeated atomic overwrite never leaves a torn file`, `store adversarial path with spaces and unicode round trips cleanly`, `store adversarial reading a directory path fails cleanly with IoError`, `store adversarial failed save never deletes or alters unrelated files` |

### Wave 13 coag campaign

`proof/coag_campaign.json` records 8 targets, 4,096 executions per target (32,768
executions), 0 failures. The two targets added after the six-target snapshot are
`wer-01-invoice-totals` and `wer-15-money-wire` (`docs/API.md`, `docs/FUZZING.md`).

## 15. Wave 20-21 additions (external audit anchor, WER-28)

Anchor goldens are structural rather than literal string values: the head is the log's
Merkle root hex (64 lowercase hex characters), the size is the entry count, and the mac is
64 lowercase hex characters produced by a keyed digest, so only its relation to head/size
and key is asserted. Tests live in `weregild/anchor_tests.blood` (10 tests) and
`weregild.store/store_anchor_tests.blood` (6 tests) and cite WER-05.

| Golden | Exact expectation | Asserted by |
|---|---|---|
| Determinism and inspect | Anchoring the same 3-entry log twice under the same key gives `a.matches(b)`; `a.inspect() == (log.root().to_hex(), 3)`, `head_hex.len() == 64` and equals `log.root()` hex; `a.mac != a.head` | `weregild/anchor_tests.blood` → `anchor same log and key is deterministic and exposes root hex and size` |
| Key separation | Two keys over the same log: `a.head == b.head`, `a.size == b.size`, `a.mac != b.mac`, `!a.matches(b)`; each anchor verifies only under its own key (`a.verify(log, k1)` true, `a.verify(log, k2)` false) | `weregild/anchor_tests.blood` → `anchor different key changes mac and fails verify`, `anchor different keys produce distinct macs and constant matches on copies` |
| Extension detection | Appending a fourth entry makes the old anchor fail `verify`; fresh anchor has `size == 4`, verifies, and `!old.matches(fresh)`; extending a log that shares a payload prefix keeps the old head distinct | `weregild/anchor_tests.blood` → `anchor old anchor fails after log is extended`, `anchor extended log with same payload prefix keeps old head distinct` |
| Rollback detection | An anchor over `["first","second","third"]` fails `verify` against the shorter valid prefix `["first","second"]` | `weregild/anchor_tests.blood` → `anchor fails on rolled back shorter prefix log` |
| Same-length rewrite detection | A rewritten log of the same length with a recomputed self-consistent chain fails `verify` against the original anchor | `weregild/anchor_tests.blood` → `anchor fails on rewritten log of the same length` |
| Empty log | Empty log anchors to `head == merkle.Digest.zero()`, `size == 0`; that anchor verifies the empty log and fails verification against any non-empty log | `weregild/anchor_tests.blood` → `anchor empty log anchors zero head and size zero and verifies only empty log` |
| Empty key | `anchor_from_log(log, [])` fails `std.Malformed` | `weregild/anchor_tests.blood` → `anchor refuses empty key with Malformed` |
| Sensitivity to size and head | The mac differs when the anchored size or the anchored head changes under the same key (same-length distinct logs, extended logs) | `weregild/anchor_tests.blood` → `anchor mac changes when size or head changes under the same key` |
| Store round-trip | `save_anchor` then `load_anchor` yields an anchor matching head, size and mac; `back.size == 3`, `inspect().0.len() == 64`, `Anchor.verify(back, log, key)` true and wrong key false | `weregild.store/store_anchor_tests.blood` → `store anchor save and load round trips head size and mac` |
| Store empty-log round-trip | Empty-log anchor file reloads with `head == zero`, `size == 0`; verifies the empty log only | `weregild.store/store_anchor_tests.blood` → `store anchor empty log round trips and verifies only empty log` |
| Anchor file tamper (structure) | A non-hex mac byte (first char `g`), a short mac line, a wrong header or a truncated anchor file fail `std.Malformed` from `load_anchor` | `weregild.store/store_anchor_tests.blood` → `store anchor non-hex mac is rejected as Malformed`, `store anchor short mac line is rejected as Malformed`, `store anchor wrong header and truncated file are rejected as Malformed` |
| Anchor file tamper (mac) | A valid-hex flipped mac loads (`load_anchor` succeeds: `head` and `size` unchanged) but fails `Anchor.verify(back, log, key)` and `!Anchor.matches(back, a)` | `weregild.store/store_anchor_tests.blood` → `store anchor valid-hex tampered mac loads but fails verify` |

## Keeping the catalogue honest

If a change alters an expected value, update the test first (with its INV-id) and then the
row here. The catalogue is documentation only; the tests are the authority. To enumerate
the current mapping of every test to its INV-id, run:

```sh
blood run weregild.gates.main -- --inv-map --map weregild weregild.model weregild.pdf \
  weregild.cli weregild.billing weregild.store weregild.fuzz weregild.bench weregild.gates
```
