# weregild — independent correctness review (WAVE 15, Lane X3; F-1/F-4/F-5 fixes in WAVE 16, Lane Y1)

Date: 2026-12-28. Scope: fresh-eyes audit of the money, tax, VAT, proration, subscription,
usage, FX, invoice and billing kernels. Toolchain: Blood 0.0.25, isolated store
`/tmp/wg-X3-db`. No core source file was edited in this lane.

New artifacts:

- `weregild/audit_correctness_tests.blood` (17 deterministic tests, each citing its INV-id)
- `weregild.billing/billing_multi_tests.blood` (6 deterministic tests, each citing its INV-id)

## Method

1. Read `SPEC.md`, `inv.toml`, and each kernel line by line, then checked each operation
   against the frozen semantics and the invariant statement.
2. Wrote targeted adversarial tests using exact decimal strings and exact integer
   comparisons only: no binary float, no regex. Failure paths assert the declared error
   class; happy paths assert exact formatted amounts and scales.
3. Ran the new tests, the scoped typecheck/lint, and the full `weregild` + `weregild.billing`
   suite.
4. Spot-checked the EU-27 standard VAT rate table against the European Commission
   "VAT rates applied in EU member countries" table and member-state sources as of
   December 2026 (including the 2025 rate changes in Estonia, Romania and Slovakia).
5. Exercised multi-period billing (three consecutive periods, numbering, per-period keys,
   instant replay, usage-only and subscription-only periods, changed customer/period).

## Findings

| ID | Area | Severity | Status | Summary |
|---|---|---|---|---|
| F-1 | `weregild.billing.run` + `InvoiceBook` | Medium | Fixed (Wave 16, lane Y1) | A new period rebuilt the book from `InvoiceBook.new(draft)`, dropping the recorded key journal. Fixed by `InvoiceBook.rebind`, which preserves the sequence counter and the journal; `billing.run` now rebinds instead of rebuilding. |
| F-2 | `weregild.usage.rate` (`Graduated`) | Low | Observation / caveat | With all-finite `up_to` tiers, quantity beyond the last cap is silently left unbilled. The reference model does the same; a plan is expected to end with an unbounded tier. |
| F-3 | `weregild.usage.rate` | Low | Observation / caveat | Tier tables are trusted as ordered/increasing; a direct `PricePlan` literal with decreasing caps is not rejected and can produce odd slices. |
| F-4 | `weregild.billing.run` | Low | Fixed (Wave 16, lane Y1) | Sequence restoration looped `seq` times (`fresh.next_number("INV")`); the `InvoiceBook.rebind` fix removes the loop, so the O(seq) restore cost is gone. |
| F-5 | `weregild.billing.effective_bps` | Low | Fixed (Wave 16, lane Y1) | `IntraEuB2C` now applies the destination member state's standard rate from `weregild.vat.oss_rule_for(customer.vat_country, .Standard)` instead of the caller's line `vat_bps`. |

### F-1 detail — cross-period idempotency journal is discarded (FIXED, Wave 16 lane Y1)

Original defect: in `weregild.billing/billing.blood` (`run`), the fresh-invoice branch did
`InvoiceBook.new(draft)`, restored only the numeric sequence with a `next_number` loop, and
assigned the fresh book back. `InvoiceBook.new` creates an empty journal, so a key recorded
for period 1 was forgotten after period 2 was billed and re-running period 1 with its
original key applied a second time.

Fixed mechanism:

- `weregild/invoice.blood`: added `pub fn InvoiceBook.rebind(book, move draft) -> InvoiceBook`
  which replaces `current` while carrying over `seq` and cloning the existing `journal`.
- `weregild.billing/billing.blood`: `run` now does `book = book.rebind(move draft)` and then
  `book.apply(...)`; the `InvoiceBook.new` call and the `next_number` restore loop are gone
  (which also removes the O(seq) restore cost, F-4).
- `weregild.billing/billing_adversarial_tests.blood`: the `applied_count` after runs with two
  distinct derived keys is now `2` (cumulative journal).

Fixed-behaviour tests:

- `weregild.billing/billing_multi_tests.blood`:
  `multi billing cross-period replay of an earlier key returns the recorded invoice`
  (runs period 1 with `cross-p1`, period 2 with `cross-p2`, then period 1 again with
  `cross-p1`: asserts `Replayed`, invoice `INV-CROSS-001`, subtotal/tax/total `EUR 100.00 /
  20.00 / 120.00`, identical PDF bytes, `book.applied_count() == 2`, `book.sequence() == 0`,
  and `next_number("INV") == "INV-000001"`).
- `weregild.billing/billing_adversarial_tests.blood`:
  `billing adversarial empty key derives from customer and period and replays` (cumulative
  applied count after a second distinct period key).

### F-5 detail — IntraEuB2C destination rate (FIXED, Wave 16 lane Y1)

`weregild.billing/billing.blood` now resolves `IntraEuB2C` through
`weregild.vat.oss_rule_for(customer.vat_country, weregild.vat.VatCategory.Standard)` in
`destination_bps`, so every line of an intra-EU B2C invoice uses the destination member
state's standard rate (`DomesticTaxable` keeps the line rate; reverse charge, export and
exempt stay `0` bps). Test in `weregild.billing/billing_tests.blood`:
`billing intra-EU B2C applies destination standard rate in two member states` (DE 1900 bps
overrides caller line rates 2000/550, tax `EUR 28.50` on `EUR 150.00`; HU 2700 bps, tax
`EUR 40.50` on `EUR 150.00`).

## Checked items (all other kernels)

- `weregild/money.blood`: `minor()` at `i64.MIN`/`i64.MAX` and overflow refusal for
  `from_major(i64.MAX, EUR)`; `from_major` scaling for 0, 2 and 3 minor-unit currencies;
  `from_decimal` ties with HalfEven/HalfAwayFromZero/Floor/Ceiling including negative ties;
  `parse` exact padding, trailing zeros, Inexact refusal for sub-minor digits in EUR and
  JPY; `add`/`sub` scale restoration and commutativity; `mul`/`div` single rounding and
  division by zero; `allocate` on negative, zero, EUR and KWD totals with exact sum;
  `sum` empty and mixed-sign slices. No defect found.
- `weregild/tax.blood`: `tax_from_gross` on half-cent ties (`0.15` at 20% -> `0.02`
  HalfEven, `0.03` HalfAwayFromZero), negative gross, zero rate, 12500 bps (> 100%),
  exact breakdown identity. No defect found.
- `weregild/vat.blood`: all 27 standard rates checked individually (see table below);
  `code_of(.EL) == "EL"`; `VatRate.text` on 550, 210 and 2550 bps; destination rate for
  `IntraEuB2C`; reverse charge zero-rated even when the country has no such category rate;
  `NoSuchRate` for Denmark reduced domestic. No wrong standard rate in the table.
- `weregild/proration.blood`: negative `kept_days`/`total_days` -> `std.Malformed`,
  `total_days == 0` -> `std.DivByZero`; `0/30`, full `30/30`, `15/30`, `31/30`, negative
  amount; `cancel_at` at start, last day, end, after end and before start; `change_plan`
  legs and net; direct-literal extreme cycle saturation without trapping. No defect found.
- `weregild/subscription.blood`: overlap at exact boundary, symmetry, disjoint ranges,
  half-open `contains`, empty cycle, inverted direct-literal range, `Cycle.new` rejection
  of reversed endpoints. No defect found.
- `weregild/usage.blood`: graduated and volume tier boundaries at 10, 20 and just above;
  per-tier rounding at 10.5; unbounded last tier; all-finite volume fallback to the last
  price; zero-price plans; empty-tier `std.Malformed`; half-open window
  `[100, 200)`; duplicate/conflict ingestion; `charge_total`. No defect found.
- `weregild/fx.blood`: directional conversions and round-trips (EUR->USD 108.23 back to
  100.00; USD->EUR 92.40; EUR->JPY 16050 back to 100.00; EUR->KWD 33.100 back to 100.00);
  EUR->EUR identity under all seven rounding modes; all 14 table currencies positive with
  EUR = 1; unknown currency (AED) fails `std.Malformed`. No defect found.
- `weregild/invoice.blood`: guard order (EmptyInvoice before MissingNumber), Draft pay ->
  NotIssued, Paid/Void absorbing, invalid transitions, journal replay returns the recorded
  Issued snapshot even after the invoice is Paid, replay with a different command still
  returns the recorded snapshot, failed apply records nothing and the key remains usable,
  numbering `INV-000001` onward, and negative-line total conservation. No defect found.
- `weregild.billing/billing.blood`: three consecutive periods with continuous numbering and
  exact totals, per-period derived keys, immediate replay of each period, usage-only period,
  subscription-only period, changed customer/period produces a new derived key. Only F-1
  above was found.

## EU-27 standard VAT rate spot-check

The table in `weregild/vat.blood` matches the December 2026 EU standard rates for all 27
member states (27/27 pass). Three values listed in the lane brief were stale pre-2025
values; the table carries the correct post-2025 rates.

| Code | Country | Table bps | Brief value | Dec-2026 rate | Verdict |
|---|---|---|---|---|---|
| AT | Austria | 2000 | 2000 | 20.00% | match |
| BE | Belgium | 2100 | 2100 | 21.00% | match |
| BG | Bulgaria | 2000 | 2000 | 20.00% | match |
| CY | Cyprus | 1900 | 1900 | 19.00% | match |
| CZ | Czechia | 2100 | 2100 | 21.00% | match |
| DE | Germany | 1900 | 1900 | 19.00% | match |
| DK | Denmark | 2500 | 2500 | 25.00% | match |
| EE | Estonia | 2400 | 2200 | 24.00% | table correct (24% since 2025-07-01) |
| EL | Greece | 2400 | 2400 | 24.00% | match |
| ES | Spain | 2100 | 2100 | 21.00% | match |
| FI | Finland | 2550 | 2550 | 25.50% | match |
| FR | France | 2000 | 2000 | 20.00% | match |
| HR | Croatia | 2500 | 2500 | 25.00% | match |
| HU | Hungary | 2700 | 2700 | 27.00% | match |
| IE | Ireland | 2300 | 2300 | 23.00% | match |
| IT | Italy | 2200 | 2200 | 22.00% | match |
| LT | Lithuania | 2100 | 2100 | 21.00% | match |
| LU | Luxembourg | 1700 | 1700 | 17.00% | match |
| LV | Latvia | 2100 | 2100 | 21.00% | match |
| MT | Malta | 1800 | 1800 | 18.00% | match |
| NL | Netherlands | 2100 | 2100 | 21.00% | match |
| PL | Poland | 2300 | 2300 | 23.00% | match |
| PT | Portugal | 2300 | 2300 | 23.00% | match |
| RO | Romania | 2100 | 1900 | 21.00% | table correct (21% since 2025-08-01) |
| SE | Sweden | 2500 | 2500 | 25.00% | match |
| SI | Slovenia | 2200 | 2200 | 22.00% | match |
| SK | Slovakia | 2300 | 2000 | 23.00% | table correct (23% since 2025-01-01) |

`row_valid` and `table_valid` invariants, code/name uniqueness, and `EL`/`CY` codes were
also verified by the new test. Reduced-rate columns follow the documented "lowest reduced
rate is recorded" policy; no standard-rate action is needed.

## Checks and measured numbers

Wave 15 (X3 lane, audit only):

- `blood --db /tmp/wg-X3-db check weregild weregild.billing`: `ok: check`.
- `blood --db /tmp/wg-X3-db lint weregild weregild.billing`: `ok: 0 lint findings`.
  The whole-workspace `blood lint` currently fails in `examples/quickstart.blood` (a
  pre-existing scaffold outside this lane).
- `blood --db /tmp/wg-X3-db test weregild/audit_correctness_tests.blood weregild.billing/billing_multi_tests.blood`:
  23 passed, 0 failed.
- `blood --db /tmp/wg-X3-db test weregild weregild.billing`: 405 passed, 0 failed
  (382 baseline + 23 new), 0 refused.

Wave 16 (Y1 lane, F-1 + F-5 fixes, store `/tmp/wg-Y1-db`):

- `blood check weregild weregild.billing`: `ok: check`.
- `blood lint weregild weregild.billing`: `ok: 0 lint findings`.
- `blood test weregild weregild.billing`: 406 passed, 0 failed, 0 refused.
- INV-id gate (`--inv-map weregild weregild.billing`): OK, 406 tests scanned.

## Files changed

Wave 15:

- `weregild/audit_correctness_tests.blood` (new)
- `weregild.billing/billing_multi_tests.blood` (new)
- `docs/CORRECTNESS_REVIEW.md` (new)

Wave 16 (Y1):

- `weregild/invoice.blood`: added `InvoiceBook.rebind`
- `weregild.billing/billing.blood`: `run` uses `InvoiceBook.rebind`; `IntraEuB2C` destination rate
- `weregild.billing/billing_multi_tests.blood`: cross-period replay test asserts the fixed behaviour
- `weregild.billing/billing_tests.blood`: IntraEuB2C destination-rate test (DE, HU)
- `weregild.billing/billing_adversarial_tests.blood`: cumulative `applied_count` assertion updated
- `proof/wer19_billing.json`: restamped with the fixed assertions
- `docs/CORRECTNESS_REVIEW.md`: F-1, F-4, F-5 statuses and Wave 16 numbers

No commits or pushes were made.

# Wave 18 (Lane A2) — second fresh-eyes audit: wire, format, billing, store, PDF, CLI

Date: 2026-12-28. Scope: the modules not covered by the Wave 15 arithmetic audit:
`weregild/wire.blood`, `weregild/format.blood`, `weregild.billing/billing.blood`,
`weregild.store/store.blood`, `weregild.pdf/write.blood` + `layout.blood`, and
`weregild.cli/main.blood`. Toolchain: Blood 0.0.25, isolated store `/tmp/wg-A2-db`.
No regex and no binary float in any new source.

New artifacts (all deterministic; every test cites its INV-id):

- `weregild/audit2_tests.blood` — wire decode validation and format edge cases
- `weregild.pdf/audit2_pdf_tests.blood` — clipping, width, pagination boundaries, xref via pkg/pdf
- `weregild.store/audit2_store_tests.blood` — escaping, section parsing, caps, prefix-append
- `weregild.billing/audit2_billing_tests.blood` — destination rates, periods, invoice_doc, pagination
- `weregild.cli/audit2_cli_tests.blood` — CLI helper tables, echo sanitisation, FX identity

## Findings

| ID | Area | Severity | Status | Summary |
|---|---|---|---|---|
| A2-1 | `weregild.cli` `.Fx` | Medium | Fixed (lane A2, `weregild.cli/main.blood`) | Same-currency conversions for non-EUR currencies were routed through EUR with two roundings, so `fx 1 JPY JPY` printed `JPY 2` and `fx 0.07 USD USD` drifted. Fixed: when `from == to`, the CLI now formats the parsed source amount directly (`same_currency_text`), matching the `weregild.fx.to_target` identity contract (WER-14). |
| A2-2 | `weregild.store` save builders | Medium | Reported to coordinator (A1 owns `store.blood`) | The save side does not enforce `MAX_LINE_BYTES` or `MAX_DOC_BYTES`. An event whose id and metric are each at the allowed 64 KiB field bound produces a 131,083-byte `EVENT` line (> `MAX_LINE_BYTES` 131,072); `save_events` succeeds and writes the file, but `load_events` rejects it with `std.Malformed`. Builders also do not reject documents over 16 MiB. This contradicts the header/LIMITS claim that "anything this adapter writes can be loaded back". Exact fix below. |
| A2-3 | `weregild.wire` `decode_money` | Low | Observation / caveat | Decoding accepts exact non-canonical decimal text: `+1.00`, `001.00`, `1e2`, `1E2`, `1.`, `.5`, `-0`, `1.000`. Every accepted value is exact and re-encodes canonically (`decode(encode(x)) = x` still holds); `-0.00` decodes to positive zero. Sub-minor digits, `NaN`/`Infinity`, `1e999999999`, `0x10`, separators and whitespace are still refused. Callers requiring canonical wire bytes should compare the re-encoded form. |
| A2-4 | `weregild.billing` `derive_key` | Low | Documented caveat (no change) | The empty-key derivation is `billing:<name>:<start_day>:<end_day>` only. Two customers with the same name and period but different country or VAT treatment share a key and the second run replays the first invoice (test pins this). Already recorded as a residual risk in `docs/SECURITY.md`; callers with non-unique names must pass explicit keys. |
| A2-5 | `weregild.billing` `BillingPeriod` | Info | Accepted behaviour | No `start_day <= end_day` validation: a zero-length (`5..5`) or reversed (`7..5`) period runs normally; both bounds are part of the derived key and replay deterministically. No invariant requires rejecting these. |
| A2-6 | `weregild.pdf` header layout | Low | Observation / caveat | A long invoice number (clipped to 50 chars inside `Invoice: …`, right-aligned at x=535, size 11) can start around x=81 pt, overlapping the `INVOICE` title (x=60..~148 pt, size 18). Purely visual overlap; the document stays valid, deterministic and escaped. |
| A2-7 | `weregild.pdf` `clip_text` comment | Info | Observation | For `max_chars <= 3` the function returns the first `max_chars` scalars without `...`; the header comment describes only the `max_chars - 3` + `...` rule. The behavioural contract ("at most `max_chars` code points") holds. |

### A2-1 detail — CLI same-currency FX drift (FIXED, lane A2)

`weregild.cli` parsed the amount in the source currency, converted it to EUR
(`fx_to_eur`), then converted EUR to the target (`fx_from_eur`). When `from == to` and
`from != "EUR"`, the two roundings can change the value, even though
`weregild.fx.to_target` guarantees exact identity for same-currency conversion (WER-14).
Measured over minor units `0..99999` through the two-hop path: USD drifts on 7,604 values
(first at 0.07), JPY on 37,695 (first at 1 JPY -> 2 JPY), KWD on 69,788 (first at 0.001).
The fix adds `same_currency_text(amount, code)`, used when `from == to`, which re-formats
the already-validated amount in its own currency. Tests in
`weregild.cli/audit2_cli_tests.blood` cover 0..4,999 minor units for USD, JPY and KWD and
also pin the old two-hop mismatch so the regression cannot return.

### A2-2 detail — store builders can emit unloadable documents (REPORTED, fix for A1)

Reproduction (in `weregild.store/audit2_store_tests.blood` style): build one
`UsageEvent { id: "a" * 65536, metric: "a" * 65536, quantity: 1, at: 1 }` and call
`save_events`. Each field passes `fit_field` (65536 escaped bytes <= `MAX_FIELD_BYTES`),
so the save succeeds; the `EVENT` line is 6 + 65536 + 1 + 65536 + 1 + 1 + 1 + 1 = 131,083
bytes, which exceeds `MAX_LINE_BYTES` (131,072), so `load_events` returns
`std.Malformed`. The builders also never compare the assembled document against
`MAX_DOC_BYTES` (16 MiB), so a large event list or audit log can be saved and then
rejected on load.

Exact fix for `weregild.store/store.blood` (do not apply from this lane):

```blood
priv fn push_checked_line(mut out: str, line: str) -> () fails { std.Malformed } {
    if line.len() > MAX_LINE_BYTES {
        fail std.Malformed { at: 0u64 }
    }
    out.push(line)
    out.push("\n")
}
```

- route every builder line (`push_line` inside `build_invoice_section`,
  `build_events_section`, `build_audit_section`) through `push_checked_line`;
- after assembling `header() + section` in `save_invoice`, `save_events`, `save_audit`,
  `append_audit` and `save_invoice_with_audit`, fail `std.Malformed` when
  `text.len() > MAX_DOC_BYTES`;
- add a test asserting `save_events` with id and metric both at 65,536 bytes fails
  `std.Malformed` and leaves the target untouched.

## Checked items (no defect found)

- `weregild/wire.blood`: field types and `deny_unknown_fields` across all six codecs;
  currency mismatch and invalid status; `vat_bps` narrowing boundary (2^32-1 accepted,
  2^32, negative and >u64 digits refused); sub-minor digits refused for EUR (0.001), JPY
  (1.5) and KWD (1.2345); `1.000` and `1.0` accepted exactly; extreme exponents, NaN and
  Inf refused without a trap; i64::MIN/MAX round-trips for EUR/JPY/KWD; escaped text
  round-trips; audit entry digest round-trip and bad-short/long/non-hex digest refusal;
  4 MiB cap and hostile deeply nested payloads (existing adversarial suite) still pass.
- `weregild/format.blood`: fallback equals `Money.format` for 10 malformed tags across
  EUR, JPY and KWD; negative zero renders without `-` in all 15 bundled locales (including
  the parsed `-0.00` form); i64::MIN/MAX render without a trap and with exact digits.
- `weregild.billing/billing.blood`: `IntraEuB2C` destination tax equals the destination
  member state's standard rate for all 27 EU rows and overrides the line rate; reverse
  charge, export and exemption zero every line in four countries; zero-length and reversed
  periods derive stable keys and replay byte-identically; `invoice_doc` maps two lines and
  formatted totals exactly; a 33-line run paginates to `Page 1 of 2` / `Page 2 of 2`
  with exact conservation; empty-key replay renders the recorded buyer from the number.
- `weregild.store/store.blood`: escaping round-trips literal `\n`, `\t`, `\r`, `\\`,
  trailing `\`, mixed control bytes and UTF-8 in invoice numbers, line descriptions, event
  ids/metrics and audit payloads; raw `\q`, `\x`, `\0`, trailing `\` and `\u0041` fail
  `Malformed`; section order is flexible while duplicate/unknown sections, orphan rows,
  extra rows and huge `LINES` counts fail; the 64 KiB field bound is exact (65,536 accepted,
  65,537 refused) and a run of 32,768 backslashes (65,536 escaped) round-trips; empty-log
  `append_audit` on a fresh path works, repeated same-log append is a no-op, shorter and
  divergent logs are refused without touching the file, and a tampered prefix fails
  `StoreError.Tampered`; `save_invoice_with_audit` loads both sections and detects
  payload tampering.
- `weregild.pdf/write.blood` + `layout.blood`: `clip_text` boundaries at 0..4 and UTF-8
  scalar cuts for CJK/accents (valid UTF-8, never above budget); `text_width` integer
  arithmetic and clipped column widths stay inside the margins; row boundaries
  0,1,30,31,32,33,63,64,65,66 paginate to `page_count_for_rows` and validate through
  `pkg/pdf` with totals emitted once and page numbers `Page N of N`; structured `items`
  clip/escape each column; 90-line `text_page` clamps y and stays one valid page; long
  header fields clip and parse; `escape_pdf_text` escapes `\`, parentheses, newline, CR
  and tab and preserves UTF-8. (Header overlap for very long numbers is A2-6.)
- `weregild.cli/main.blood`: 27 EU country codes and 6 categories accept only exact
  spellings; 14 currency codes case-sensitive; `echo_arg` replaces control bytes and DEL,
  keeps UTF-8, caps at 64 chars plus `...`; malformed amounts (empty, comma, 3 decimals in
  EUR, overflow exponent, unknown currency) fail declared errors.

## Checks and measured numbers (Wave 18, lane A2)

- `blood --db /tmp/wg-A2-db check weregild weregild.pdf weregild.store weregild.billing weregild.cli`: `ok: check`.
- `blood --db /tmp/wg-A2-db lint weregild weregild.pdf weregild.store weregild.billing weregild.cli`: `ok: 0 lint findings`.
- `blood --db /tmp/wg-A2-db test` on the five new files: 33 picked, 33 passed, 0 failed, 0 refused.
- `blood --db /tmp/wg-A2-db test` (full workspace): 643 picked/passed, 0 failed, 0 refused.
- INV-id gate (`weregild.gates.main -- --inv-map` over all nine roots): `OK (643 tests scanned)`.

## Files changed (Wave 18, lane A2)

- `weregild/audit2_tests.blood` (new)
- `weregild.pdf/audit2_pdf_tests.blood` (new)
- `weregild.store/audit2_store_tests.blood` (new)
- `weregild.billing/audit2_billing_tests.blood` (new)
- `weregild.cli/audit2_cli_tests.blood` (new)
- `weregild.cli/main.blood` (same-currency FX identity fix, A2-1)
- `docs/CORRECTNESS_REVIEW.md` (this Wave 18 section)

No commits or pushes were made. `store.blood`, `wire.blood` and `invoice.blood` were not
touched (owned by A1 this wave); A2-2 is handed to the coordinator with the patch above.
