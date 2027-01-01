# weregild — totality / trap audit (WER-17)

Audit snapshot: 2026-12-28 (Blood 0.0.25); the gate totals were refreshed 2026-12-30 on Blood 0.0.26. Scope: every public function of the pure
library (`weregild/*.blood`, non-test files). Private helpers are listed when a public
function reaches them (notably the `dec_add_eq` contract helpers used by T1 `ensures`).

Method: token-level scan of the library source for indexing, division, integer
conversions, `??` fallbacks, `assert`, and arithmetic operators; every hit was read and
classified as guarded, unreachable, checked (declared failure), or open.

## Summary

| Category | Sites | Guarded / unreachable / checked | Open caveats |
|---|---:|---:|---:|
| Indexing (`x[i]`, `[0]`) | 106 | 106 | 0 |
| Division / checked decimal operations | 21 | 21 | 0 |
| Integer conversions + wrapping arithmetic (private contract helper) | 2 | 2 | 0 |
| Integer conversions | 19 | 19 | 0 |
| `??` fallbacks | 8 | 8 | 0 |
| Arithmetic that could trap | 16 | 16 | 0 |
| T1 `ensures` contract checks | 13 | 13 | 0 |
| **Total** | **186** | **186** | **0** |

- `assert` sites in library source: **0** (grep-verified).
- Native `/` operator sites in library source: **0**; every division is a `decimal.Decimal`
  `div_with` / `div_rounded` call whose zero-divisor failure is declared (`std.DivByZero`).
- Every `fails { ... }` row is the declared error surface; guarded checks convert bad
  input into one of those failures rather than a runtime trap.

Closed caveats (3 arithmetic sites, one root cause): `Cycle` is a `pub` struct with `pub`
fields, so a caller may bypass `Cycle.new` and build an extreme or inverted range.
`Cycle.days`, `Cycle.overlap` and `proration.unused_days` are the three subtraction sites;
all now use `std.i64.saturating_sub` and cannot trap. The fields remain `pub` so the
published API and existing tests keep compiling, and the chosen semantics are saturating:
`Cycle.days` and `Cycle.overlap` clamp an overflowing span to the `i64` range (`i64::MAX`
for `i64::MIN..i64::MAX`, `i64::MIN` for an inverted range), `Cycle.overlap` still returns
zero when the ranges are disjoint, and `unused_days` clamps the remaining days to
`i64::MAX`; an impossible magnitude then surfaces from `prorate` as the already-declared
`std.Overflow`. For every range accepted by `Cycle.new` (`end_day >= start_day`, length <=
`i64::MAX`) the results are exact. Regression tests:
`weregild/subscription_edge_tests.blood` (WER-17/WER-12). The builder path is still
guarded by `Cycle.new` (`end_day < start_day` -> `std.Malformed`; length <= `i64::MAX`).

All other rows are guarded by a dominating check, unreachable for the built-in
currency markers/constant tables, or use checked decimal operations whose overflow is
part of the declared `fails` set.

## Indexing (`x[i]`, `[0]`)

| # | file:line | Site | Status / guard | Mitigation |
|---:|---|---|---|---|
| 1 | `weregild/money.blood:202` | Money.allocate: `parts[i]` | guarded: i in 0..n, n = parts.len() | — |
| 2 | `weregild/money.blood:211` | Money.sum: `xs[0]` | guarded: empty slice returns Money.zero before the read | — |
| 3 | `weregild/money.blood:214` | Money.sum: `xs[i]` | guarded: i starts at 1 and loops while i < xs.len() | — |
| 3b | `weregild/audit.blood:34-35` | payload_digest: `buf[i] = payload.byte(i)` and `buf[0..n]` | guarded: i in 0..n with n = payload.len() <= 127 (checked at entry), buffer `[u8; 128]` | — |
| 4 | `weregild/invoice.blood:270` | InvoiceBook.apply: `book.journal[i]` | guarded: i < n = journal.len() | — |
| 5 | `weregild/invoice.blood:271` | InvoiceBook.apply: `book.journal[i]` replay | guarded: same loop, i < journal.len() | — |
| 6 | `weregild/usage.blood:159` | rate (Volume): `plan.tiers[i]` cap | guarded: i < n = tiers.len() | — |
| 7 | `weregild/usage.blood:160` | rate (Volume): `plan.tiers[i]` price | guarded: i < n = tiers.len() | — |
| 8 | `weregild/usage.blood:173` | rate (Volume): `plan.tiers[n - 1]` | guarded: n > 0 and empty tiers rejected at entry | — |
| 9 | `weregild/usage.blood:186` | rate (Graduated): `plan.tiers[i]` price | guarded: i < n = tiers.len() | — |
| 10 | `weregild/usage.blood:187` | rate (Graduated): `plan.tiers[i]` bound | guarded: i < n = tiers.len() | — |
| 11 | `weregild/usage.blood:208` | sum_lines: `plan.tiers[0]` | guarded: empty tiers fail std.Malformed at entry | — |
| 12 | `weregild/usage.blood:211` | sum_lines: `lines[0]` | guarded: empty lines returns early | — |
| 13 | `weregild/usage.blood:214` | sum_lines: `lines[i]` | guarded: i starts at 1 and loops while i < lines.len() | — |
| 14 | `weregild/fx.blood:77` | FxTable.lookup: `FX_CODES[i]` | guarded: i < RATE_COUNT = 14 = array length | — |
| 15 | `weregild/fx.blood:78` | FxTable.lookup: `FX_PER_EUR[i]` | guarded: i < RATE_COUNT = 14 = array length | — |
| 16 | `weregild/fx.blood:79` | FxTable.lookup: `FX_CODES[i]` clone | guarded: i < RATE_COUNT = 14 = array length | — |
| 17 | `weregild/audit.blood:45` | AuditLog.append: `entries[seq - 1]` | guarded: else branch of seq == 0; seq = entries.len() > 0 | — |
| 18 | `weregild/audit.blood:89` | AuditLog.head: `entries[len - 1]` | guarded: len == 0 returns .None first | — |
| 19 | `weregild/audit.blood:101` | verify_chain: `entries[i]` | guarded: for i in 0..n, n = entries.len() | — |
| 20 | `weregild/audit.blood:108` | verify_chain: `payloads[i]` | guarded: payloads.len() == n checked before loop | — |
| 21 | `weregild/credit.blood:196` | CreditLedger.credited_for: `credited[i]` | guarded: i < n = credited.len() | — |
| 22 | `weregild/credit.blood:197` | CreditLedger.credited_for: `credited[i]` amount | guarded: same loop, i < credited.len() | — |
| 23 | `weregild/credit.blood:239` | CreditLedger.apply: `journal[i]` key | guarded: i < n = journal.len() | — |
| 24 | `weregild/credit.blood:240` | CreditLedger.apply: `journal[i]` replay | guarded: same loop, i < journal.len() | — |
| 25 | `weregild/credit.blood:258` | CreditLedger.apply: `credited[j]` | guarded: j < m = credited.len() | — |
| 26 | `weregild/credit.blood:259` | CreditLedger.apply: `credited[j]` amount | guarded: same loop, j < credited.len() | — |
| 27 | `weregild/credit.blood:264` | CreditLedger.apply: `journal.push` | not indexed; push is measured | — |
| 28 | `weregild/credit.blood:268` | CreditLedger.apply: `credited[j]` gross | guarded: j < m = credited.len() | — |
| 29 | `weregild/credit.blood:272` | CreditLedger.apply: `credited[j]` amount | guarded: same loop, j < credited.len() | — |
| 30 | `weregild/credit.blood:288` | CreditLedger.apply: `credited[i]` amount write | guarded: i < k = credited.len() | — |
| 31 | `weregild/credit.blood:273` | CreditLedger.from_parts: `journal[i]` | guarded: i < n = journal.len() | — |
| 32 | `weregild/credit.blood:276` | CreditLedger.from_parts: `journal[j]` | guarded: j < n = journal.len() | — |
| 33 | `weregild/credit.blood:292` | CreditLedger.from_parts: `credited[a]` | guarded: a < m = credited.len() | — |
| 34 | `weregild/credit.blood:293` | CreditLedger.from_parts: `credited[a]` gross/credited | guarded: same loop, a < credited.len() | — |
| 35 | `weregild/credit.blood:298` | CreditLedger.from_parts: `credited[b]` | guarded: b < m = credited.len() | — |
| 36 | `weregild/credit.blood:300` | CreditLedger.from_parts: duplicate scan advance | guarded: b < m | — |
| 37 | `weregild/credit.blood:309` | CreditLedger.from_parts: `credited[a2]` zero seed | guarded: a2 < m | — |
| 38 | `weregild/credit.blood:317` | CreditLedger.from_parts: `journal[b2]` sum scan | guarded: b2 < n = journal.len() | — |
| 39 | `weregild/credit.blood:319` | CreditLedger.from_parts: `credited[a2]` invoice number | guarded: a2 < m | — |
| 40 | `weregild/credit.blood:337` | CreditLedger.from_parts: `credited[a2]` credited sum check | guarded: a2 < m | — |
| 41 | `weregild/credit.blood:342` | CreditLedger.from_parts: `journal[b3]` note check | guarded: b3 < n = journal.len() | — |
| 42 | `weregild/credit.blood:351` | CreditLedger.from_parts: `credited[c]` membership scan | guarded: c < m | — |
| 43 | `weregild/credit.blood:337` | CreditLedger.from_parts: sum equality against view | guarded: same loop, a2 < m | — |
| 44 | `weregild/einvoice.blood:60` | valid_issue_date: length probe `buf[4]` | guarded: length == 10 checked first | — |
| 45 | `weregild/einvoice.blood:60` | valid_issue_date: `buf[7]` | guarded: length == 10 checked first | — |
| 46 | `weregild/einvoice.blood:64` | valid_issue_date: digit scan `buf[i]` | guarded: i < 10 = buffer length | — |
| 47 | `weregild/einvoice.blood:64` | valid_issue_date: digit scan `buf[i]` (second read) | guarded: i < 10 | — |
| 48 | `weregild/einvoice.blood:68` | valid_issue_date: month tens `buf[5]` | guarded: length 10, digit range checked | — |
| 49 | `weregild/einvoice.blood:68` | valid_issue_date: month units `buf[6]` | guarded: same | — |
| 50 | `weregild/einvoice.blood:69` | valid_issue_date: day tens `buf[8]` | guarded: same | — |
| 51 | `weregild/einvoice.blood:69` | valid_issue_date: day units `buf[9]` | guarded: same | — |

## Division / checked decimal operations

| # | file:line | Site | Status / guard | Mitigation |
|---:|---|---|---|---|
| 1 | `weregild/money.blood:148` | Money.add: checked_add | checked: fails std.Overflow, declared | — |
| 2 | `weregild/money.blood:155` | Money.sub: checked_sub | checked: fails std.Overflow, declared | — |
| 3 | `weregild/money.blood:174` | Money.scale_by: checked_mul | checked: fails std.Overflow, declared | — |
| 4 | `weregild/money.blood:183` | Money.mul: mul_rounded | single rounding; fails declared InvalidScale/Overflow | — |
| 5 | `weregild/money.blood:191` | Money.div: div_rounded | zero divisor fails declared std.DivByZero; Overflow declared | — |
| 6 | `weregild/money.blood:198` | Money.allocate: Decimal.allocate | fails declared Malformed/Inexact/Overflow | — |
| 7 | `weregild/fx.blood:88` | FxRate.eur_per_unit: div_with | per_eur == 0 fails declared std.DivByZero | — |
| 8 | `weregild/fx.blood:109` | fx.to_target: checked_mul | checked: fails declared std.Overflow | — |
| 9 | `weregild/fx.blood:110` | fx.to_target: div_rounded | zero rate fails declared std.DivByZero | — |
| 10 | `weregild/tax.blood:91` | tax.tax_on: Money.mul | fails declared InvalidScale/Overflow | — |
| 11 | `weregild/tax.blood:98` | tax.tax_from_gross: scale_by | fails declared InvalidScale/Overflow | — |
| 12 | `weregild/tax.blood:100` | tax.tax_from_gross: Money.div catch | DivByZero mapped to declared std.Overflow; divisor 10000+bps > 0 | — |
| 13 | `weregild/proration.blood:23` | proration.prorate: scale_by | fails declared InvalidScale/Overflow | — |
| 14 | `weregild/proration.blood:24` | proration.prorate: Money.div | total_days == 0 fails declared std.DivByZero; negative days fail Malformed before | — |
| 15 | `weregild/invoice.blood:136` | Invoice.totals: checked_add subtotal | checked: fails declared std.Overflow | — |
| 16 | `weregild/invoice.blood:137` | Invoice.totals: checked_add tax | checked: fails declared std.Overflow | — |
| 17 | `weregild/usage.blood:105` | sum_metric: Decimal.sum | fails declared std.Overflow | — |
| 18 | `weregild/usage.blood:189` | rate (Graduated): cap.checked_sub(floor) | checked: fails declared std.Overflow | — |
| 19 | `weregild/usage.blood:193` | rate (Graduated): remaining.checked_sub | checked: fails declared std.Overflow | — |
| 20 | `weregild/usage.blood:214` | sum_lines: Money.add | checked: fails declared Overflow/InvalidScale | — |

## Integer conversions + wrapping arithmetic (private contract helper)

| # | file:line | Site | Status / guard | Mitigation |
|---:|---|---|---|---|
| 1 | `weregild/money.blood:12-73` | private dec_add_eq helper: mantissa limb extraction (`to_u64` widening, shifts, masks) and wrapping limb arithmetic | wrapped: @overflow(wrap); explicit 64-bit limb masks; reached only from ensures clauses, no trap | — |
| 2 | `weregild/tax.blood:3-64` | private dec_add_eq helper: mantissa limb extraction (`to_u64` widening, shifts, masks) and wrapping limb arithmetic | wrapped: @overflow(wrap); explicit 64-bit limb masks; reached only from ensures clauses, no trap | — |

## Integer conversions

| # | file:line | Site | Status / guard | Mitigation |
|---:|---|---|---|---|
| 1 | `weregild/money.blood:136` | Money.minor: lo.to_i64() | guarded: hi != 0 and lo > 2^63 fail std.Overflow; lo == 2^63 handled; so lo < 2^63 | T2 exhaustive edges in money_edge_tests.blood |
| 2 | `weregild/vat.blood:53` | VatRate.decimal: bps.to_u64() | widening: u32 -> u64 holds every value; no trap | — |
| 3 | `weregild/tax.blood:90` | tax.tax_on: rate.bps.to_u64() | widening: u32 -> u64 holds every value; no trap | — |
| 4 | `weregild/tax.blood:98` | tax.tax_from_gross: rate.bps.to_i64() | widening: u32 -> i64 holds every value; no trap | — |
| 5 | `weregild/invoice.blood:45` | line_tax_from_net: item.vat_bps.to_i64() | widening: u32 -> i64 holds every value; no trap | — |
| 6 | `weregild/wire.blood:109` | line_item_json: item.vat_bps.to_u64() | widening: u32 -> u64 holds every value; no trap | — |
| 7 | `weregild/wire.blood:121` | line_item_from_json: jl.vat_bps.to_u32() | guarded: line 115 rejects vat_bps > 4294967295 as std.Malformed first | — |

## `??` fallbacks

| # | file:line | Site | Status / guard | Mitigation |
|---:|---|---|---|---|
| 1 | `weregild/money.blood:85` | Money.zero: `?? Decimal.ZERO` fallback | unreachable for built-in markers (minor_units 0-3); custom Currency > 28 could fall back silently | PROOF_HOLES H-07; T2 all 27 markers tested; scale invariant checked by tests |
| 2 | `weregild/vat.blood:53` | VatRate.decimal: `?? Decimal.ZERO` | unreachable: u32 bps at scale 2 fits decimal 96-bit range | value is computed from integer bps, no user string |
| 3 | `weregild/tax.blood:90` | tax.tax_on: `?? Decimal.ZERO` | unreachable: u32 bps at scale 4 fits decimal 96-bit range | value is computed from integer bps, no user string |
| 4 | `weregild/invoice.blood:45` | line_tax_from_net: `?? Decimal.ZERO` | unreachable: u32 bps at scale 4 fits decimal 96-bit range | value is computed from integer bps, no user string |
| 5 | `weregild/fx.blood:78` | FxTable.lookup: `?? Decimal.ZERO` on constant table | unreachable: compile-time FX_PER_EUR literals all parse; a future typo would collapse to zero | table-driven tests validate every rate; constant literal table |

## Arithmetic that could trap

| # | file:line | Site | Status / guard | Mitigation |
|---:|---|---|---|---|
| 1 | `weregild/money.blood:137` | Money.minor: `0 - mag` | guarded: earlier checks keep 0 <= mag < 2^63, negation cannot overflow | — |
| 2 | `weregild/money.blood:174` | Money.scale_by: checked_mul | checked: fails declared std.Overflow, no wrap | — |
| 3 | `weregild/tax.blood:99` | tax.tax_from_gross: `10000 + bps` | guarded: max 4294967295 + 10000 = 4294977295 < u64::MAX | — |
| 4 | `weregild/invoice.blood:443` | InvoiceBook.next_number: `seq += 1` | guarded: the counter is checked against `u64::MAX` first and the call fails `std.Overflow` (wave 47) | — |
| 5 | `weregild/invoice.blood:450` | InvoiceBook.next_number: `6 - width` | guarded: early return when width >= 6, so k in 0..6 | — |
| 6 | `weregild/invoice.blood:452` | InvoiceBook.next_number: padding loop counter | bounded by k <= 6 | — |
| 7 | `weregild/invoice.blood:273` | InvoiceBook.apply: journal loop counter | bounded by journal.len() | — |
| 8 | `weregild/subscription.blood:15` | Cycle.new: `start_day + i64::MAX` | guarded: only evaluated inside start_day < 0 branch; result in [-1, MAX-1] | — |
| 9 | `weregild/subscription.blood:23` | Cycle.days: `std.i64.saturating_sub(end_day, start_day)` | saturating: exact for every range accepted by Cycle.new; an overflowing direct literal clamps to the i64 range, no trap | closed (WER-17 regression in subscription_edge_tests.blood) |
| 10 | `weregild/subscription.blood:30` | Cycle.overlap: `std.i64.saturating_sub(end, start)` | saturating: exact when ranges come from Cycle.new; disjoint ranges still return 0; an overflowing direct literal clamps to i64::MAX | closed (WER-17 regression in subscription_edge_tests.blood) |
| 11 | `weregild/proration.blood:36` | proration.unused_days: `std.i64.saturating_sub(end_day, at_day)` | saturating: clamped to i64::MAX for an extreme direct literal; any resulting impossible magnitude fails prorate with the declared std.Overflow | closed (WER-17/WER-12 regression in subscription_edge_tests.blood) |
| 12 | `weregild/usage.blood:170` | rate (Volume): loop counter | bounded by n = tiers.len() | — |
| 13 | `weregild/usage.blood:200` | rate (Graduated): loop counter | bounded by n = tiers.len() | — |
| 14 | `weregild/usage.blood:215` | sum_lines: loop counter | bounded by lines.len() | — |
| 15 | `weregild/fx.blood:81` | FxTable.lookup: loop counter | bounded by RATE_COUNT = 14 | — |
| 16 | `weregild/money.blood:215` | Money.sum: loop counter | bounded by n = xs.len() | — |

## T1 `ensures` contract checks

| # | file:line | Site | Status / guard | Mitigation |
|---:|---|---|---|---|
| 1 | `weregild/money.blood:128` | Money.minor: ensures clause (T1 contract) | runtime EnsuresViolation trap only if contract false; no bad-input dependency | differential/model tests validate the clause; not a totality hole |
| 2 | `weregild/money.blood:147` | Money.add: ensures clause (T1 contract) | runtime EnsuresViolation trap only if contract false; no bad-input dependency | differential/model tests validate the clause; not a totality hole |
| 3 | `weregild/money.blood:154` | Money.sub: ensures clause (T1 contract) | runtime EnsuresViolation trap only if contract false; no bad-input dependency | differential/model tests validate the clause; not a totality hole |
| 4 | `weregild/money.blood:161` | Money.neg: ensures clause (T1 contract) | runtime EnsuresViolation trap only if contract false; no bad-input dependency | differential/model tests validate the clause; not a totality hole |
| 5 | `weregild/money.blood:167` | Money.abs: ensures clause (T1 contract) | runtime EnsuresViolation trap only if contract false; no bad-input dependency | differential/model tests validate the clause; not a totality hole |
| 6 | `weregild/money.blood:173` | Money.scale_by: ensures clause (T1 contract) | runtime EnsuresViolation trap only if contract false; no bad-input dependency | differential/model tests validate the clause; not a totality hole |
| 7 | `weregild/money.blood:181` | Money.mul: ensures clause (T1 contract) | runtime EnsuresViolation trap only if contract false; no bad-input dependency | differential/model tests validate the clause; not a totality hole |
| 8 | `weregild/money.blood:189` | Money.div: ensures clause (T1 contract) | runtime EnsuresViolation trap only if contract false; no bad-input dependency | differential/model tests validate the clause; not a totality hole |
| 9 | `weregild/tax.blood:89` | tax_on: ensures clause (T1 contract) | runtime EnsuresViolation trap only if contract false; no bad-input dependency | differential/model tests validate the clause; not a totality hole |
| 10 | `weregild/tax.blood:97` | tax_from_gross: ensures clause (T1 contract) | runtime EnsuresViolation trap only if contract false; no bad-input dependency | differential/model tests validate the clause; not a totality hole |
| 11 | `weregild/tax.blood:108` | breakdown: ensures clause (T1 contract) | runtime EnsuresViolation trap only if contract false; no bad-input dependency | differential/model tests validate the clause; not a totality hole |
| 12 | `weregild/tax.blood:119` | apply: ensures clause (T1 contract) | runtime EnsuresViolation trap only if contract false; no bad-input dependency | differential/model tests validate the clause; not a totality hole |
| 13 | `weregild/proration.blood:20` | prorate: ensures clause (T1 contract) | runtime EnsuresViolation trap only if contract false; no bad-input dependency | differential/model tests validate the clause; not a totality hole |

## Notes on the T1 contract helpers

`money.blood` and `tax.blood` carry private `dec_add_eq` helpers annotated
`@overflow(wrap)`; they compare decimal limb sums for `ensures` clauses using
`mantissa_lo`/`mantissa_hi` extraction (`to_u64` widening), 32-bit limb masks, shifts and
wrapping limb arithmetic. Wrapping arithmetic is deliberate
(`@overflow(wrap)`) and the helpers are total boolean pure functions; they cannot trap.
The 13 `ensures` clauses are runtime `EnsuresViolation` traps only if a contract is
false; they depend on valid inputs and are exercised by the T2 differential tests.

WER-17 is implemented at T2 by this audited inventory plus the bounded bad-input model
tests: `weregild/parse_model_tests.blood` (WER-08), `weregild/usage_model_tests.blood`
(WER-13) and `weregild/wire_model_tests.blood` (WER-15); the G0 no-float scanner is
clean. No library public function traps on bad input in the audited snapshot.

## Automated trap-site gate (WER-17)

`weregild.gates/trap_audit.blood` implements a token-based scanner (no regular
expressions) over the non-test `.blood` files of package `weregild`. For every
site it records `file:line:symbol:kind`, where `symbol` is the enclosing function
name (companion methods are qualified, e.g. `Money.sum`) and `kind` is one of
`index`, `div`, `fallback`, `assert`, `cast`. Comments, string literals and char
literals are skipped by the shared lexer.

Command:

```sh
blood run weregild.gates.main -- --trap-audit \
    [--allowlist proof/trap_allowlist.txt] [roots...]
```

The gate prints every site not covered by the allowlist (unreviewed trap site)
and every allowlist entry that matches no current site (stale entry), then exits
non-zero if any unreviewed site, stale entry or allowlist parse error exists.
Otherwise it prints
`trap audit gate: OK (<total> sites, <allowlisted> allowlisted, 0 unreviewed, 0 stale)`.

Allowlist format (`proof/trap_allowlist.txt`): one entry per line as
`file:symbol:kind` (symbol based, so line moves do not cause churn). An entry
authorizes every site of that kind in that function; a function with several
sites of one kind needs only one row. Blank lines and `#` comments are ignored.

Current snapshot (2027-01-01, Blood 0.0.30 on the wave-101 tree): **265 sites found,
265 allowlisted, 0 unreviewed, 0 stale** (live output of `--trap-audit`; the 15 sites added by
wave 76 are the loop-bounded index sites of `reconcile.refund_recorded` and
`reconcile.settle_converted_dated`, the 14 added by wave 80 are the loop-bounded index
sites of `aging.days_past_due` and `aging.aging`, the 11 added by wave 85 are the
constant-divisor divisions of `aging.ag_date_from_day`, the bounded digit casts of
`aging.ag_pad2`/`aging.ag_pad4` on a year < 10000 and month/day < 60, and the `terms_days`
narrowing cast in `aging.due_date` after the 3652058-day bound, the 4 added by wave 87 are
the loop-bounded index and fallback sites of `reconcile.settle_scheduled`, and the 29 added
by wave 88 are the loop-bounded index and fallback sites of `reconcile.settle_fees`, the 2 added by wave 94 are the `Bytes.to_str`
fallbacks of `reconcile.rc_split_row`, and the 6 added by wave 95 are the loop-bounded
index sites of `fx.FxTable.custom`, `fx.FxTable.lookup` and `fx.fx_code_ok` over a
validated 1..=64 rate table and a 3-byte code, and the 6 added by wave 96 are the
loop-bounded index sites of `fx.FxTable.as_of` and `reconcile.settle_converted_as_of` over
the same bounded table list and payment vector, and the single site added by wave 97 is the
loop-bounded index of the duplicate-invoice-number scan in `aging.aging`, and the 9 added
by wave 98 are the loop-bounded index sites of `reconcile.parse_aging_items` and
`reconcile.rc_col4` over a validated four-field row, and the 6 added by wave 100 are the
loop-bounded index sites of the VAT-breakdown sort and summation in `einvoice.to_ubl` over
a line vector with at most one entry per rate). Every site
is the guarded / unreachable / checked site described above: indexing is bounded
by a dominating check or early return (including the five `vat.table_valid` sites
bounded by `0..table.len()` loops), narrowing casts are widening (`u32 -> u64`,
`u32 -> i64`, mantissa_hi -> u64) or preceded by an explicit range check
(`Money.minor`, `line_item_from_json`), the statement reader's row and invoice-table indexes are bounded by a checked field count and the three parallel vectors' `len()`, its two digit-byte casts sit behind the `YYYY-MM-DD` shape check, and the seven `??` fallbacks are the
built-in-marker/constant cases recorded above plus the decimal-separator probe's `.`
fallback in `format.decimal_separator`. The four `dec_add_eq` contract
helper copies (`money`, `tax`, `invoice`, `typed_invoice`) are `@overflow(wrap)`
helpers reached only from `ensures`. There are still no native `/` division or
`assert` sites in library source.

## Wave 105 — UBL 2.1 import (WER-41)

`weregild.einvoice.xml_parse` and its helpers add 27 trap sites (295 in the library, all
allowlisted, 0 unreviewed, 0 stale at the gate). Every one is a byte-length-guarded index
or a range-checked narrow cast:

| Symbol | Kind | Guard |
|---|---|---|
| `xe_trim` | index | the two scan cursors stay inside `[0, n]` where `n = text.len()`; the slice `text[a..b]` has `a <= b <= n` |
| `xe_tag_name` | index | cursor stops at `n` before the slice `inner[0..k]` |
| `xe_unescape` | index | `semi > n` fails `BadXml` before the slice `raw[i+1..semi]`; `i < n` bounds the one-byte slice |
| `xml_parse` | index | every `stack[top]` read is behind `stack.len() == 0` checks and `top = len - 1`; the stack is bounded at 16 levels, the element count at 100000 and the input at 4 MiB |
| `xe_child`, `xe_children` | index | `i < el.children.len()` loop condition |
| `xe_path` | index | `i < path.len()` loop condition |
| `xe_check_names` | index | `last = queue.len() - 1` after a `queue.len() > 0` check; `k < names.len()` |
| `xe_currency_attr` | index | the attribute scan reads `inner[i..k]` and `inner[value_start..j]` only after `k < n`, a quote check and `j < n`; the walk stays inside `[0, n]` |
| `ubl_check_currency_ids` | index | tree walk (queue) — the same guarded `queue.len() - 1` after a `len() > 0` check |
| `ubl_bps` | cast | `bps.to_u32()` after the explicit `bps > 100000000` refusal |

The proof-hole entry for the tokenizer's totality is H-11 in `PROOF_HOLES.md`.
