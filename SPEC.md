# weregild — frozen semantics (SPEC)

This file is the contract every implementation and the reference model must satisfy.
Changing a paragraph here requires changing `inv.toml` and re-discharging the affected
obligations.

## 1. Money

`Money<C>` is a value in a single currency `C` with `minor_units(C)` decimal places.

- Representation: exact `decimal.Decimal` (never binary float), amount scale always equals
  `C.minor_units()` (invariant WER-18).
- Construction: `from_minor(i64)`, `from_major(i64)` (scaled exactly), `from_decimal(d, r)`
  (quantized with explicit rounding), `parse(text)` (exact: digits beyond the minor unit
  fail `decimal.Inexact`, WER-06/WER-08).
- Arithmetic: `add`, `sub`, `scale_by(factor: i64)`, `mul(qty, r)`, `div(divisor, r)`.
  `mul` and `div` round once directly into the minor unit (no double rounding, WER-06).
  Any overflow is `std.Overflow`; no value wraps or saturates (WER-09).
- Allocation: `allocate(weights)` splits the total so the shares sum exactly to the total
  (largest remainder, WER-07).
- Currencies are distinct types: mixing `Money<A>` and `Money<B>` is a compile error (WER-03).

## 2. Tax

- `VatRate` is a basis-point integer (`bps`, 1 % = 100 bps) exposed as an exact decimal.
- The EU-27 table is compile-time data; `rule_for(country, category)` returns `Option`.
- `tax_on(net, rate, r) = round(net * bps / 10000, r)` into the currency's minor unit.
- `tax_from_gross(gross, rate, r) = round(gross * bps / (10000 + bps), r)`.
- `gross = net + tax` exactly in the currency; `apply` returns zero tax with the treatment
  tag for reverse charge, export and exemption, and the destination rate for intra-EU B2C.

## 3. Invoice

- A line: `net = round(unit_price * quantity, HalfEven)`, `tax = round(net * bps / 10000,
  HalfEven)`, `gross = net + tax`.
- Totals: `subtotal = Σ net`, `tax = Σ tax`, `total = Σ gross = subtotal + tax` (WER-01).
- Lifecycle states `Draft`, `Issued`, `Paid`, `Void`; commands `add_line`, `issue`, `pay`,
  `void` follow the transition relation in `weregild.invoice`:
  - Draft → Issued (`issue`, needs ≥ 1 line and a non-empty number)
  - Issued → Paid (`pay`)
  - Draft | Issued → Void (`void`)
  - `Paid` and `Void` are terminal (WER-04).
- Idempotency: an `InvoiceBook` applies a command under an `IdempotencyKey`; a repeated key
  returns the recorded invoice as `Replayed` without mutating state, numbering or journal
  (WER-02). A failed command records nothing.
- Numbering: `PREFIX-000001`, `PREFIX-000002`, ... strictly increasing, no gaps on one book.

## 3b. Credit notes

- A `CreditNote` reverses all or part of an invoice named by `invoice_number`; its lines
  are ordinary invoice `LineItem`s and its totals are the invoice totals of those lines
  (WER-01, WER-29): `subtotal = Σ net`, `tax = Σ tax`, `total = subtotal + tax`.
- Lifecycle states `Draft`, `Issued`, `Void`; `add_line` only on `Draft`; `issue` needs
  ≥ 1 line, a non-empty number and a non-empty invoice reference; `Void` is terminal.
- A `CreditLedger` keeps, per invoice number, the cumulative gross credited, a journal of
  applied idempotency keys and the credit-note number counter:
  - numbers are `PREFIX-000001`, `PREFIX-000002`, ... strictly increasing, gap-free;
  - `apply` accepts an Issued note with a strictly positive total only when the cumulative
    credit after it stays at or below the invoice gross, otherwise `OverCredit`;
  - a repeated key returns the recorded note as `Replayed` without changing the credited
    total, the journal or the counter; a refusal records nothing (WER-30).

## 3c. E-invoice export

- `weregild.einvoice.to_ubl` renders a UBL 2.1 / EN 16931 invoice: document id, issue date
  (`YYYY-MM-DD`), currency code, supplier and customer parties (name, VAT id, country),
  `TaxTotal`, `LegalMonetaryTotal` (line extension, tax exclusive, tax inclusive, payable)
  and one `cac:InvoiceLine` per line with its net, unit price and VAT percent.
- Amounts are the invoice arithmetic of §3 (single rounding, exact minor units); the text
  of every field is escaped (`&`, `<`, `>`, `"`, `'`) so invoice text cannot inject markup.
- The output is byte-identical for identical inputs (WER-31).

## 4. Subscription proration

- `Cycle` is a half-open day range `[start_day, end_day)`; length must fit in `i64`.
- `prorate(amount, kept_days, total_days, r) = round(amount * kept_days / total_days, r)`
  with a single rounding into the minor unit; `total_days == 0` fails `std.DivByZero`,
  negative days fail `std.Malformed`; `prorate(amount, total, total) == amount` exactly and
  `0 ≤ prorate ≤ amount` for `0 ≤ kept ≤ total` and `amount ≥ 0` (WER-12).
- `change_plan` returns `{ credit, charge, net = charge − credit }`; `cancel_at` credits
  unused days.

## 5. Usage

- An event has `id`, `metric`, `quantity > 0`, `at`. Ingestion is idempotent by event `id`:
  the first accepted event counts once, a repeated payload is `Duplicate`, a different
  payload under the same id is `Conflict` (WER-13).
- Totals over a window `[from, to)` sum exact decimals per metric.
- Tier rating (`Graduated` | `Volume`) rounds once per tier line into minor units; a plan
  with no tiers fails `std.Malformed`.

## 6. FX and formatting

- A dated ECB-style table of `per_eur` exact decimals. Conversion goes through EUR with a
  single rounding into the target currency's minor unit; EUR → EUR is the identity exactly
  (WER-14). An unknown currency fails `std.Malformed`.
- Locale formatting delegates to glotte; an unparseable locale tag falls back to
  `Money.format`.

## 7. Audit

- `AuditLog` is append-only. Entry `i` hash commits to `seq`, the previous entry hash
  (`Digest.zero()` at genesis) and `hash_leaf(payload)` using `pkg/merkle` SHA-256
  (WER-05). `verify()` recomputes the whole chain; any payload/seq/hash change or dropped
  entry breaks it. `root()` is the Merkle root over entry hashes; inclusion proofs verify.

## 8. Wire format

- Deterministic compact JSON with exact decimal strings. `decode(encode(x)) = x` exactly;
  a mismatched or unknown currency fails (`WireError.CurrencyMismatch`), sub-minor digits
  fail `decimal.Inexact` (WER-15).

## 9. PDF

- Emitted documents start with `%PDF-1.7`, end with `%%EOF`, carry a byte-accurate xref
  table and validate through `pkg/pdf` with the expected page count (WER-16). Output is
  deterministic for the same input; text is escaped (backslash, parentheses, newlines).
  Multi-page layout paginates at the fixed row capacity and numbers pages `Page N of M`.

## 10. Totality

- No public function traps: bad input returns a declared failure, never a bounds-check or
  arithmetic trap (WER-17). No binary floating point appears in library source (WER-10).
