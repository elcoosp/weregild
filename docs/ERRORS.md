# weregild — error model

weregild uses Blood's typed error model. There are no exceptions and no error strings as
control flow: every fallible function declares a **flat `fails { ... }` set** naming exactly
the error types it can produce, values are returned normally, and errors travel through `?`.
A function that calls a fallible function must either list that error in its own `fails` set
(propagating with `?`) or handle it (`?? fallback`, `try { } catch { ... }`).

Error types are plain values (`Copy` where noted, `Eq`/`Show` derived on the library types),
so they can be matched, compared and formatted deterministically. The library package is
pure: no error carries I/O, secrets or unbounded context.

## Error types

### Shared / dependency errors

| Type | Shape | Meaning | Typical cause in weregild |
|---|---|---|---|
| `std.Malformed` | `{ at: u64 }` (private offset) | A parser or validator rejected its input; `at` is the byte offset of the first offending byte. | Malformed number in `Money.parse`; unknown FX currency; `Cycle.new` with `end_day < start_day`; `Plan.new` with `period_days <= 0`; negative day counts in proration; `Money.allocate` with empty or all-zero weights; non-UTF-8 bytes in `weregild.pdf.bytes_to_str`; wire input over `MAX_DECODE_BYTES` (4 MiB); store documents over 16 MiB, lines over 128 KiB, escaped fields over 64 KiB or out-of-range section counts. |
| `std.Overflow` | `{}` | An exact checked operation would not fit the numeric type; nothing wraps or saturates. | `decimal` `checked_add`/`checked_sub`/`checked_mul` overflow; rescale overflow in `Money.from_major` / `from_decimal`; `Money.minor` when the amount does not fit `i64`; proration/fx/tax overflow. |
| `std.DivByZero` | `{}` | A checked division by zero. | `Money.div` with a zero divisor; `prorate` / `change_plan` / `cancel_at` with `total_days == 0` (or a plan with zero period, prevented by `Plan.new`); `FxRate.eur_per_unit` on a zero rate. |
| `decimal.InvalidScale` | `{ pub scale: u32 }` | A decimal scale was outside `0..=28` (or a rescale to such a scale was requested). | `Money.from_minor` / `from_major` / `from_decimal` / `parse` / arithmetic with a custom currency whose `minor_units()` exceeds 28 (built-in markers are 0–3, so unreachable via public constructors with built-ins). |
| `decimal.Inexact` | `{}` | An exact-mode decimal operation would have discarded a non-zero fractional digit. | `Money.parse("12.345", EUR)` (more digits than the minor unit); wire `decode_money("1.234", EUR)`; declared on `Money.allocate` (unreachable for a valid `Money`, whose scale already matches the currency). |
| `std.json.Bad` | `{ .. }` (dependency) | `std.json` rejected syntactically invalid or wrongly typed JSON. | Every `weregild.wire.decode_*` function on empty, malformed, wrongly typed or trailing JSON; also a missing/extra field in the typed JSON structs. |
| `std.sys.IoError` | `{ .. }` (dependency) | An OS file operation failed (edge packages only). | `weregild.store.save_*`/`load_*`/`append_audit`/`verify_audit_file` when the path cannot be read, written or listed; `weregild.gates.main` when a listed `.blood` file cannot be read/listed. |

`std.Malformed`, `std.Overflow`, `std.DivByZero`, `std.json.Bad` and `std.sys.IoError` are
prelude/dependency types; match them with `std.Malformed { .. }`,
`std.Overflow { .. }` (or `{ }`), `std.DivByZero { .. }`, `std.json.Bad { .. }`,
`std.sys.IoError { .. }`. `decimal.InvalidScale` exposes `scale`; `decimal.Inexact`
carries no payload.

### Library error types

#### `weregild.vat.NoSuchRate`

```blood
@derive(Copy, std.Eq, std.Show)
pub struct NoSuchRate {
    pub country: EuCountry
    pub category: VatCategory
}
```

The member state has no rate of the requested category (for example `.DK` + `.Reduced`, or
`.BG` + `.SuperReduced`). This is deliberately an error, not a silent 0%: a caller must
decide whether the supply is zero-rated/exempt or the category was wrong. Only raised by
`weregild.tax.apply`.

#### `weregild.invoice.InvoiceError`

```blood
@derive(Copy, Eq, Show)
pub enum InvoiceError {
    InvalidTransition { from: InvoiceStatus, to: InvoiceStatus }
    NotIssued
    AlreadyPaid
    EmptyInvoice
    MissingNumber
}
```

| Variant | Meaning | When |
|---|---|---|
| `InvalidTransition { from, to }` | The state machine does not allow `from -> to`. | `issue` on `Issued`/`Paid`/`Void` (`to = Issued`); `void` on `Paid`/`Void` (`to = Void`); `pay` on `Void` (`to = Paid`); `add_line` on `Issued`/`Paid`/`Void` (`to = Draft`, the edit attempt). |
| `NotIssued` | `pay` called on a `Draft`. | Transition `Draft -> Paid` is refused before issuing. |
| `AlreadyPaid` | `pay` called on a `Paid` invoice. | Repeated payment attempt. |
| `EmptyInvoice` | `issue` called on an invoice with zero lines. | `issue` checks line count first. |
| `MissingNumber` | `issue` called on an invoice with an empty `number`. | `issue` checks the number after line count. |

`Invoice.status` tells the caller the current state; `InvalidTransition.from`/`to` reports
the exact edge. A refused command in `InvoiceBook.apply` fails `InvoiceError` and records
**nothing**: the key stays unused and may be retried after the state is corrected.

Invoice transition table (rows = current status, cells = result):

| Current | `add_line` | `issue` | `pay` | `void` |
|---|---|---|---|---|
| `Draft` | `Draft` (ok) | `Issued` | fail `NotIssued` | `Void` |
| `Issued` | fail `InvalidTransition { Issued, Draft }` | fail `InvalidTransition { Issued, Issued }` | `Paid` | `Void` |
| `Paid` | fail `InvalidTransition { Paid, Draft }` | fail `InvalidTransition { Paid, Issued }` | fail `AlreadyPaid` | fail `InvalidTransition { Paid, Void }` |
| `Void` | fail `InvalidTransition { Void, Draft }` | fail `InvalidTransition { Void, Issued }` | fail `InvalidTransition { Void, Paid }` | fail `InvalidTransition { Void, Void }` |

#### `weregild.usage.UsageError`

```blood
@derive(Copy, Eq)
pub enum UsageError {
    EmptyId
    EmptyMetric
    NonPositiveQuantity
}
```

| Variant | Meaning |
|---|---|
| `EmptyId` | The event `id` is the empty string (idempotency key missing). |
| `EmptyMetric` | The event `metric` is the empty string. |
| `NonPositiveQuantity` | The event `quantity` is zero or negative; usage quantities must be strictly positive. |

Raised by `UsageEvent.new`, `UsageEvent.validate` and `UsageLedger.ingest` (which validates
before storing, so a malformed event is never recorded).

#### `weregild.wire.WireError`

```blood
@derive(Copy, Eq, Show)
pub enum WireError {
    CurrencyMismatch
    InvalidStatus
}
```

| Variant | Meaning | When |
|---|---|---|
| `CurrencyMismatch` | The JSON `currency` field does not equal the decoder's marker `C` / `cur.code()`. | `decode_money`, `decode_totals`, `decode_line_item` (unit-price currency), `decode_invoice` (top-level currency and every line's unit price). |
| `InvalidStatus` | The invoice `status` string is not one of `Draft`, `Issued`, `Paid`, `Void`. | `decode_invoice`. |

JSON syntax/type errors surface as `std.json.Bad`; amount text errors surface as
`std.Malformed` (not a decimal), `decimal.Inexact` (too many fraction digits for the
marker's minor unit), `decimal.InvalidScale` or `std.Overflow`. Every public decoder first
rejects an input longer than `weregild.wire.MAX_DECODE_BYTES` (4,194,304 bytes, 4 MiB)
with `std.Malformed` before `std.json.decode` runs; encoders are uncapped.
`decode_line_item` refuses a `vat_bps > 4294967295` as `std.Malformed`;
`decode_audit_entry` returns `merkle.Error` (`InvalidHex`, `MalformedEncoding`,
`InvalidDigestLength`) for bad digest text and `std.Malformed` for an oversized payload.

#### `weregild.store.StoreError`

```blood
@derive(Copy, Eq, Show)
pub enum StoreError {
    Tampered
}
```

| Variant | Meaning | When |
|---|---|---|
| `Tampered` | The stored `@audit` section does not re-derive from its payloads: a payload, `seq`, `prev`, `payload_hash` or `hash` was changed, or an entry was added/dropped/reordered relative to the recomputed chain. | `load_audit`, `load_audit_payloads`, `load_audit_checked`, and the stored-prefix check inside `append_audit`. |

`verify_audit_file` maps the same condition to `false` instead of failing. Structural file
problems (missing header, unknown/duplicate section, wrong row count, malformed decimal/u64,
unknown status, invalid event, currency mismatch) fail `std.Malformed`; a missing or
unreadable path fails `std.sys.IoError`. Resource bounds also fail `std.Malformed`: a
document over 16 MiB (`MAX_DOC_BYTES`), a line over 128 KiB (`MAX_LINE_BYTES`), an escaped
text field over 64 KiB (`MAX_FIELD_BYTES`), or a declared `LINES`/`COUNT` greater than the
actual row count (range-checked before any arithmetic). Saves refuse fields that would
exceed the 64 KiB bound before writing.

#### `merkle.Error` (dependency)

`weregild.audit` never exposes `merkle.Error` in its `fails` sets. `AuditLog.verify_inclusion`
internally catches every variant and returns `false`. The variants are: `EmptyTree`,
`IndexOutOfRange { index, tree_size }`, `InvalidProofLength { expected, actual }`,
`AlgorithmMismatch { expected, actual }`, `TreeSizeMismatch { expected, actual }`,
`LeafIndexMismatch { expected, actual }`, `RootMismatch`, `InvalidDigestLength { actual }`,
`InvalidHex { at }`, `MalformedEncoding { at }`. `pkg/merkle` itself is pre-alpha/unaudited
(see [SECURITY.md](SECURITY.md)).

### Non-error outcomes

These enums are return values, not `fails` errors; handle them with `match` or the helper
methods:

- `weregild.invoice.Outcome<C>` — `Applied { invoice, key }` or `Replayed { invoice, key }`.
  A replay is a normal, successful idempotent outcome, not an error. Helpers:
  `Outcome.invoice`, `Outcome.key`, `Outcome.is_applied`, `Outcome.is_replayed`.
- `weregild.usage.Ingest` — `Accepted` (new event stored), `Duplicate` (same id, same
  payload; nothing stored) or `Conflict` (same id, different payload; nothing stored). A
  `Conflict` usually means an upstream idempotency-key collision or tampering; treat it as an
  integrity alert, do not overwrite.
- `weregild.vat.rule_for` / `oss_rule_for` / `effective_rate` return `Option<VatRate>`;
  `.None` means "no rate for this member state and category"; `tax.apply` converts `.None`
  into `NoSuchRate`.

## Per-module `fails` sets

Every fallible public function, grouped by module. Functions not listed are infallible.
Signatures are abbreviated to the function name plus its `fails` set; see
[API.md](API.md) for full signatures.

### `weregild.money`

| Function | `fails` | Triggers and notes |
|---|---|---|
| `Money.from_minor` | `{ decimal.InvalidScale }` | Scale of `cur.minor_units()` > 28 (unreachable for built-in markers). |
| `Money.from_major` | `{ decimal.InvalidScale, std.Overflow }` | Rescale overflow for very large major values. |
| `Money.from_decimal` | `{ decimal.InvalidScale, std.Overflow }` | Quantises to minor units with the caller's rounding; rescale can overflow. |
| `Money.parse` | `{ std.Malformed, std.Overflow, decimal.InvalidScale, decimal.Inexact }` | `Malformed` = not a decimal string; `Inexact` = too many fraction digits for the currency; `Overflow`/`InvalidScale` = numeric/scale limits. |
| `parse_money` (`weregild.format`) | `{ std.Malformed, decimal.InvalidScale, decimal.Inexact, std.Overflow }` | `Malformed` = not a well-formed amount in that locale (empty, repeated decimal separator, malformed group, trailing separator, currency code or symbol, unparseable locale tag); `Inexact` = non-zero digits beyond the currency's minor unit (trailing zeros rescale exactly), mixed grouping separators are `Malformed`; the rest delegate to `Money.parse`. |
| `parse_payments` (`weregild.reconcile`) | `{ std.Malformed, decimal.InvalidScale, decimal.Inexact, std.Overflow }` | `Malformed` = a row without exactly three fields, a field containing a double quote, a date that is not a real Gregorian `YYYY-MM-DD` calendar date, an unparseable locale tag, or a zero/negative amount; `Inexact` = digits beyond the currency's minor unit; `Overflow` = an amount past `i64` minor units. |
| `reconcile` (`weregild.reconcile`) | `{ decimal.InvalidScale, std.Overflow }` | Declared by `Invoice.totals` / `Money.minor` while reading each invoice's gross; an unmatched or ambiguous payment is a normal result, not a failure. |
| `settle` (`weregild.reconcile`) | `{ std.Malformed, decimal.InvalidScale, std.Overflow }` | `Malformed` = a payment amount that is zero or negative; `InvalidScale`/`Overflow` are declared by `Invoice.totals` / `Money.minor` on `Issued` invoices and by the `i64` guard on the unapplied total; a non-`Issued` or non-positive-gross invoice is skipped without reading its totals, and an unpaid or over-paid invoice is a normal result. |
| `settle_with_fee` (`weregild.reconcile`) | `{ std.Malformed, decimal.InvalidScale, std.Overflow, std.DivByZero }` | `Malformed` = a fee rate above 10000 basis points or a payment whose net after the fee is zero or negative; the rest as `settle`. |
| `settle_scheduled` (`weregild.reconcile`) | `{ std.Malformed, decimal.InvalidScale, std.Overflow, std.DivByZero }` | `Malformed` = a schedule rate above 10000 basis points, a negative `floor_minor`, or a payment whose net after the scheduled fee is zero or negative; the rest as `settle`. |
| `settle_fees` (`weregild.reconcile`) | `{ std.Malformed, decimal.InvalidScale, std.Overflow, std.DivByZero }` | `Malformed` = a schedule rate above 10000 basis points, a negative `floor_minor`, or a payment whose net after the scheduled fee is zero or negative; the rest as `settle`. |
| `settle_converted` (`weregild.reconcile`) | `{ std.Malformed, decimal.InvalidScale, std.Overflow, std.DivByZero }` | `Malformed` = a source or target currency code the FX table does not carry (including a same-currency payment in a code the table lacks), or a converted amount that rounds to zero or below; the rest as `settle` and `fx.to_target`. |
| `settle_converted_dated` (`weregild.reconcile`) | `{ std.Malformed, decimal.InvalidScale, std.Overflow, std.DivByZero }` | `Malformed` = a payment whose date matches no table in `tables`, an empty table list, two tables carrying the same `FxTable.date`, a source or target currency code the matched table does not carry, or a converted amount that rounds to zero or below; the rest as `settle` and `fx.to_target`. |
| `refund` (`weregild.reconcile`) | `{ std.Malformed, std.Overflow }` | `Malformed` = an empty or unknown invoice number, a zero or negative refund, a refund larger than the settlement's paid amount, or a prior journal row with an empty or duplicate number, a negative gross, paid outside `0..=gross`, or an outstanding amount that is not `gross - paid`; `Overflow` from `Money.minor`. |
| `refund_recorded` (`weregild.reconcile`) | `{ std.Malformed, std.Overflow }` | `Malformed` = the whole `refund` refusal set, or a `reason` that is empty once trimmed, longer than 200 bytes or contains a control byte, a `date` that is not a real ISO `YYYY-MM-DD` calendar date, or an existing `RefundRecord` with an empty invoice number, a non-positive amount, an invalid reason or an invalid date; `Overflow` from `Money.minor`. |
| `resume` (`weregild.reconcile`) | `{ std.Malformed, decimal.InvalidScale, std.Overflow }` | `Malformed` = a prior settlement with a negative or above-gross paid amount, a prior invoice absent from `invoices` or not `Issued`, a prior gross that differs from the invoice gross, or a prior naming the same invoice twice; the rest as `settle`. |
| `lock_exclusive` (`weregild.store`) | `{ std.sys.IoError, std.Malformed }` | `Malformed` = another holder holds the non-blocking exclusive OS lock on `<path>.oslock` (`IoKind.WouldBlock`); `IoError` = the lock file cannot be opened or locked. |
| `unlock_exclusive` (`weregild.store`) | `{ std.sys.IoError }` | `IoError` = the OS unlock call failed; the descriptor is closed either way. |
| `acquire_lock` (`weregild.store`) | `{ std.sys.IoError, std.Malformed }` | `Malformed` = `<path>.lock` already exists (another writer holds it); `IoError` = the lock file cannot be created or written. |
| `release_lock` (`weregild.store`) | `{ std.sys.IoError }` | `IoError` = the lock file exists but cannot be removed; releasing when no lock exists succeeds. |
| `acquire_lock_ttl` (`weregild.store`) | `{ std.sys.IoError, std.Malformed }` | `Malformed` = `<path>.lock` exists and is younger than `ttl_ms` or has no readable `created_ns` record (an unreadable lock file is also reported as `Malformed`); `IoError` = the lock file cannot be removed, created or written. |
| `save_invoice_locked`, `save_book_locked`, `save_credit_ledger_locked`, `save_events_locked`, `save_audit_locked`, `save_invoice_with_audit_locked`, `save_anchor_locked`, `save_reconciliation_locked`, `save_refund_journal_locked`, `save_settled_journal_locked`, `save_statement_locked` (`weregild.store`) | `{ std.sys.IoError, std.Malformed }` | `Malformed` = `<path>.lock` already exists (or the plain writer refuses its input); `IoError` = the lock or document cannot be read or written. The lock is released on both success and failure. |
| `append_audit_locked` (`weregild.store`) | `{ std.sys.IoError, std.Malformed, StoreError }` | As `append_audit`, bracketed by the single-writer lock; `Malformed` includes a held `<path>.lock`. |
| `save_reconciliation` / `load_reconciliation` (`weregild.store`) | `{ std.sys.IoError, std.Malformed }` | `IoError` = the file cannot be read or written; `Malformed` = a settlement with a negative gross, paid outside `0..=gross`, or outstanding not equal to `gross - paid`, an empty invoice number, a foreign currency code, a count that disagrees with the rows, two `SETTLE` rows for the same invoice, or a document without an `@recon` section. |
| `save_refund_journal` / `load_refund_journal` (`weregild.store`) | `{ std.sys.IoError, std.Malformed }` | `IoError` = the file cannot be read or written; `Malformed` = a settlement with a negative gross, paid outside `0..=gross`, outstanding not equal to `gross - paid`, an empty or duplicate invoice number; a refund record with an empty invoice number, a non-positive or unparseable amount, an invalid reason (empty/over-200-byte/control-byte once trimmed) or a non-calendar ISO date; a negative or unparseable unapplied total; a foreign currency code; a `SETTLES`/`REFUNDS` count that disagrees with the rows; an extra, missing or truncated field; or a document without an `@refunds` section. |
| `save_settled_journal` / `load_settled_journal` (`weregild.store`) | `{ std.sys.IoError, std.Malformed }` | `IoError` = the file cannot be read or written; `Malformed` = a settlement with a negative gross, paid outside `0..=gross`, outstanding not `gross - paid`, an empty or duplicate invoice number; a fee record with an empty invoice number, a negative or unparseable fee, an invoice absent from the settlements or two `FEE` rows for the same invoice; a negative or unparseable unapplied total; a foreign currency code; a `SETTLES`/`FEES` count that disagrees with the rows; an extra, missing or truncated field; or a document without an `@settled` section. |
| `save_statement` / `load_statement` (`weregild.store`) | `{ std.sys.IoError, std.Malformed }` | `IoError` = the file cannot be read or written; `Malformed` = an empty or over-200-byte customer, a control byte in the customer or a row, a malformed `as_of` date, an unknown currency code, malformed or non-JSON text, a missing or extra field, a truncated file, a JSON line past the 128 KiB line cap (and so a document the store would refuse), or a document without an `@statement` section or with zero or extra rows. |
| `Money.minor` | `{ std.Overflow }` | Amount magnitude does not fit signed `i64`. |
| `Money.add` | `{ decimal.InvalidScale, std.Overflow }` | Checked addition overflow. |
| `Money.sub` | `{ decimal.InvalidScale, std.Overflow }` | Checked subtraction overflow. |
| `Money.scale_by` | `{ decimal.InvalidScale, std.Overflow }` | Checked multiplication by an `i64` factor. |
| `Money.mul` | `{ decimal.InvalidScale, std.Overflow }` | `mul_rounded` overflow; one rounding into minor units. |
| `Money.div` | `{ decimal.InvalidScale, std.DivByZero, std.Overflow }` | Zero divisor; `div_rounded` overflow. |
| `Money.allocate` | `{ decimal.InvalidScale, std.Malformed, decimal.Inexact, std.Overflow }` | `Malformed` = empty weights or all-zero weights; `Overflow` = weight sum/result overflow; `Inexact` declared but unreachable for a scale-correct `Money`. |
| `Money.sum` | `{ decimal.InvalidScale, std.Overflow }` | Checked accumulation of a slice. |

Infallible: `Money.zero`, accessors (`amount`, `minor_units`, `currency_code`, `symbol`,
`format`), `neg`, `abs`, comparisons and predicates (`cmp`, `lt`, `le`, `gt`, `ge`, `min`,
`max`, `is_zero`, `is_negative`, `is_positive`, `exact_eq`).

### `weregild.tax`

| Function | `fails` | Triggers and notes |
|---|---|---|
| `tax_on` | `{ decimal.InvalidScale, std.Overflow }` | `Money.mul` by the exact rate factor. |
| `tax_from_gross` | `{ decimal.InvalidScale, std.Overflow }` | Integer scale then `Money.div`; the impossible `DivByZero` arm is mapped to `std.Overflow`. |
| `breakdown` | `{ decimal.InvalidScale, std.Overflow }` | `tax_on` plus `Money.add`. |
| `apply` | `{ decimal.InvalidScale, std.Overflow, weregild.vat.NoSuchRate }` | `NoSuchRate` when `vat.effective_rate` returns `.None` (domestic/intra-EU B2C with no rate for that country and category). |

### `weregild.invoice`

| Function | `fails` | Triggers and notes |
|---|---|---|
| `LineItem.net` | `{ decimal.InvalidScale, std.Overflow }` | `unit_price * quantity`, one HalfEven rounding. |
| `LineItem.tax` | `{ decimal.InvalidScale, std.Overflow }` | `net * vat_bps / 10000`, one HalfEven rounding. |
| `LineItem.gross` | `{ decimal.InvalidScale, std.Overflow }` | `net + tax`. |
| `Invoice.add_line` | `{ InvoiceError }` | `InvalidTransition` unless the invoice is `Draft`. |
| `Invoice.issue` | `{ InvoiceError }` | `EmptyInvoice`, `MissingNumber`, or `InvalidTransition` unless `Draft`. |
| `Invoice.pay` | `{ InvoiceError }` | `NotIssued` from `Draft`, `AlreadyPaid` from `Paid`, `InvalidTransition` from `Void`. |
| `Invoice.void` | `{ InvoiceError }` | `InvalidTransition` from `Paid` or `Void`. |
| `Invoice.totals` | `{ decimal.InvalidScale, std.Overflow }` | Recomputes line nets and taxes on demand; sums exactly. |
| `InvoiceBook.apply` | `{ InvoiceError }` | Same state-machine errors as the direct calls; a replay never fails and a failed command records no key. |
| `InvoiceBook.apply_once` | `{ InvoiceError }` | Linear one-shot key variant; consumes the key; same replay/failure semantics as `apply`. |
| `billing.run` | `{ InvoiceError, decimal.InvalidScale, std.Overflow }` | A failed run (empty invoice, line overflow) leaves the caller's book exactly as it was: no key recorded, no rebind. |
| `InvoiceBook.next_number` | `{ std.Overflow }` | Counter at `u64::MAX` cannot advance; the book is left unchanged. |

Infallible: `IdempotencyKey.from`, `value`, `is_empty`, `matches`, `Outcome.invoice`, `key`,
`is_applied`, `is_replayed`, `OneShotKey.from`, `OneShotKey.into_key`, `OneShotKey.value`.

`weregild.typed_invoice` wraps the same state machine in a type-state layer:
`TypedInvoice.add_line` (Draft only), `issue` (Draft only), `pay` (Issued only), `void`
(`DraftState | IssuedState`, via the `Voidable` trait), `invoice`, `number`,
`runtime_status`, `line_count`, `totals`; its fallible methods fail only `{ InvoiceError }`
and its accessors are infallible. Illegal transitions are compile errors, not runtime errors.

### `weregild.credit`

| Function | `fails` | Triggers and notes |
|---|---|---|
| `CreditNote.add_line` | `{ CreditError }` | `InvalidTransition` unless the note is `Draft`. |
| `CreditNote.issue` | `{ CreditError }` | `EmptyCreditNote`, `MissingNumber`, `MissingInvoiceRef`, or `InvalidTransition` unless `Draft`. |
| `CreditNote.void` | `{ CreditError }` | `InvalidTransition` from `Void`. |
| `CreditNote.totals` | `{ decimal.InvalidScale, std.Overflow }` | Recomputes the note totals from its lines with the invoice line arithmetic (WER-01). |
| `CreditLedger.next_number` | `{ std.Overflow }` | Counter at `u64::MAX` cannot advance; the ledger is left unchanged. |
| `CreditLedger.from_parts` | `{ std.Malformed }` | Rebuilds a persisted ledger: duplicate journal keys, duplicate credited invoice numbers, credited above gross, or a counter at `u64::MAX` all fail. |
| `CreditLedger.apply` | `{ CreditError, decimal.InvalidScale, std.Overflow }` | `EmptyCreditNote` / `MissingNumber` / `MissingInvoiceRef` for a malformed note, `NotIssued` for a Draft note, `InvalidTransition` for a Void note, `NonPositiveCredit` when the note total is not strictly positive, `GrossMismatch` when a later credit names a different gross for the same invoice, `OverCredit` when the cumulative credit would pass the invoice gross. A replay never fails, and a refusal records nothing (no journal entry, no credited change, no counter move). |

#### `weregild.credit.CreditError`

```blood
@derive(Copy, Eq, Show)
pub enum CreditError {
    InvalidTransition { from: CreditStatus, to: CreditStatus }
    NotIssued
    EmptyCreditNote
    MissingNumber
    MissingInvoiceRef
    NonPositiveCredit
    OverCredit
    GrossMismatch
}
```

| Variant | Meaning | When |
|---|---|---|
| `InvalidTransition { from, to }` | The credit-note state machine does not allow `from -> to`. | `add_line` on `Issued`/`Void`; `issue` on `Issued`/`Void`; `void` on `Void`; `apply` on a `Void` note (`to = Issued`). |
| `NotIssued` | `apply` called with a `Draft` note. | Credits only accept issued notes. |
| `EmptyCreditNote` | `issue` called with zero lines. | Checked first. |
| `MissingNumber` | `issue` called with an empty note number. | Checked second. |
| `MissingInvoiceRef` | `issue` called with an empty `invoice_number`. | Checked third. |
| `NonPositiveCredit` | `apply` on a note whose gross total is zero or negative. | Checked before the gross bound. |
| `OverCredit` | `apply` would push the cumulative credit past the invoice gross. | The ledger stays exactly as it was. |
| `GrossMismatch` | `apply` names an `invoice_gross` different from the one the invoice's first credit fixed. | The gross cap cannot be widened (or narrowed) after the first credit; the ledger stays exactly as it was. |

Infallible: `CreditNote.new`, `line_count`, `CreditOutcome.note`, `key`, `is_applied`,
`is_replayed`, `CreditLedger.new`, `sequence`, `note_count`, `credited_for`.

### `weregild.einvoice`

| Function | `fails` | Triggers and notes |
|---|---|---|
| `to_ubl` | `{ EinvoiceError, decimal.InvalidScale, std.Overflow }` | `EmptyInvoice` for an empty or Void invoice, `MissingNumber` for a blank number, `MissingPartyName`/`MissingPartyVat`/`MissingPartyCountry` for a blank party field, `BadIssueDate` for a date that is not a real calendar day `YYYY-MM-DD`, `InvalidCharacter` when a text field contains a character XML 1.0 forbids. |

| `parse_ubl` | `{ UblError, decimal.InvalidScale, std.Overflow }` | `NotUbl` for a root element other than `Invoice`, `DuplicateElement` for a second sibling with a name the model reads once (a second `cbc:ID`, `cbc:TaxAmount`, `cac:TaxTotal`, a second party field), `BadXml` for malformed markup (mismatched or unclosed tag, DOCTYPE, CDATA section, second root, non-whitespace text outside the root, nesting over 16 levels, more than 100000 elements, more than 4 MiB), `UnsupportedEntity` for an entity other than the five predefined ones or a character reference, `MissingNumber` for a blank document id, `BadIssueDate` for a date that is not a real calendar day, `MissingCurrency`/`CurrencyMismatch` for a missing currency or one other than the caller's (including any `currencyID` attribute, in either quote style), `MissingParty` for a missing supplier or customer field, `MissingLineField` for a missing line element, `BadQuantity`/`BadAmount`/`BadTaxRate` for a quantity, amount or VAT percent text that does not parse (a percent finer than 0.01 or above 100000000 bps), `UnsupportedTaxCategory` for a tax category other than `S` (on a line or on a VAT breakdown row), `UnsupportedElement` for any element outside the mapped UBL subset, `NoLines` for a document with no `cac:InvoiceLine`, `AmountMismatch` for a line net, tax total, monetary total or VAT breakdown row that disagrees with the exact line arithmetic. |
| `parse_ubl_credit_note` | `{ UblError, decimal.InvalidScale, std.Overflow }` | The same triggers over a `CreditNote` document, with the referenced invoice id required in `cac:BillingReference`. |

Infallible: `Party.new`, `escape_xml`, `valid_issue_date`, `xml_text_ok`, `UblError` values.

### `weregild.subscription`

| Function | `fails` | Triggers and notes |
|---|---|---|
| `Cycle.new` | `{ std.Malformed }` | `end_day < start_day`, or `end_day - start_day` would overflow `i64` (`start_day < 0` and `end_day > start_day + i64::MAX`). |
| `Plan.new` | `{ std.Malformed }` | `period_days <= 0`. |

Infallible: `Cycle.days`, `Cycle.overlap`, `Cycle.contains`, `Subscription.new`,
`Subscription.trial`, `activate`, `cancel`.

### `weregild.proration`

| Function | `fails` | Triggers and notes |
|---|---|---|
| `prorate` | `{ std.Malformed, std.DivByZero, decimal.InvalidScale, std.Overflow }` | `Malformed` = `kept_days < 0` or `total_days < 0`; `DivByZero` = `total_days == 0`; overflow from `scale_by`/`div`. |
| `change_plan` | `{ std.Malformed, std.DivByZero, decimal.InvalidScale, std.Overflow }` | Both legs use `prorate`; `net` uses `Money.sub`. |
| `cancel_at` | `{ std.Malformed, std.DivByZero, decimal.InvalidScale, std.Overflow }` | `prorate` plus `Money.sub`. |

### `weregild.usage`

| Function | `fails` | Triggers and notes |
|---|---|---|
| `UsageEvent.new` | `{ UsageError }` | Validates via `UsageEvent.validate`. |
| `UsageEvent.validate` | `{ UsageError }` | `EmptyId`, `EmptyMetric`, `NonPositiveQuantity`. |
| `UsageLedger.ingest` | `{ UsageError }` | Validates before storing; malformed events are never stored. |
| `UsageLedger.total` | `{ std.Overflow }` | Decimal sum overflow over the whole ledger. |
| `UsageLedger.total_between` | `{ std.Overflow }` | Decimal sum overflow over `[from, to)`. |
| `rate` | `{ std.Malformed, decimal.InvalidScale, std.Overflow }` | `Malformed` = plan has no tiers; one `Money.mul` per tier slice; graduated bounds `checked_sub`. |
| `charge` | `{ std.Malformed, std.Overflow, decimal.InvalidScale }` | `total_between` then `rate` (so an empty tier table also fails `std.Malformed`). |
| `charge_total` | `{ std.Malformed, std.Overflow, decimal.InvalidScale }` | `total_between`, `rate`, sum of lines. |
| `UsageLedger.rollup` | `{ std.Malformed, std.Overflow, decimal.InvalidScale }` | Same as `charge_total`, returning `Rated`. |

Infallible: `UsageLedger.new`, `len`, `ids`.

### `weregild.fx`

| Function | `fails` | Triggers and notes |
|---|---|---|
| `FxRate.eur_per_unit` | `{ std.DivByZero, std.Overflow }` | Reciprocal of `per_eur`; zero rate or overflow. |
| `to_target` | `{ decimal.InvalidScale, std.DivByZero, std.Overflow, std.Malformed }` | `Malformed` = source or target currency absent from the table (case-sensitive); cross-rate arithmetic errors. |
| `to_eur` | `{ decimal.InvalidScale, std.DivByZero, std.Overflow, std.Malformed }` | `to_target` with EUR. |
| `eur_to` | `{ decimal.InvalidScale, std.DivByZero, std.Overflow, std.Malformed }` | `to_target` from EUR. |

Infallible: `FxTable.reference`, `FxTable.from_date`, `FxTable.date`, `FxTable.lookup`
(returns `Option<FxRate>`).

### `weregild.format` and `weregild.audit`

`weregild.format`'s two formatters are infallible (an unparseable locale falls back to
`Money.format`); `parse_money` fails `std.Malformed` on a malformed amount or locale tag and
`decimal.Inexact` on digits beyond the currency's minor unit. Every public function in
`weregild.audit` is infallible. Audit verification returns `bool`
(`verify`, `verify_chain`, `verify_inclusion`), with merkle errors mapped to `false`.

### `weregild.wire`

| Function | `fails` | Triggers and notes |
|---|---|---|
| `decode_money` | `{ std.json.Bad, WireError, std.Malformed, std.Overflow, decimal.InvalidScale, decimal.Inexact }` | JSON syntax/type error; currency mismatch; invalid amount text; sub-minor digits; overflow/scale; input over 4 MiB and a missing, non-integer (a string `"1"` included) or unknown (`0`, `-1`, `2`, ...) `schema` version are `std.Malformed`. |
| `decode_line_item` | `{ std.json.Bad, WireError, std.Malformed, std.Overflow, decimal.InvalidScale, decimal.Inexact }` | As `decode_money` for the unit price; `vat_bps > u32::MAX` is `std.Malformed`; exact quantity parse; a missing, non-integer or unknown `schema` version on the line item or its unit price is `std.Malformed`. |
| `decode_totals` | `{ std.json.Bad, WireError, std.Malformed, std.Overflow, decimal.InvalidScale, decimal.Inexact }` | Currency mismatch or any of the three amount fields malformed/inexact; a missing, non-integer or unknown `schema` version is `std.Malformed`. |
| `decode_invoice` | `{ std.json.Bad, WireError, std.Malformed, std.Overflow, decimal.InvalidScale, decimal.Inexact }` | Unknown status (`InvalidStatus`), top-level or line currency mismatch, malformed line fields; a missing, non-integer or unknown `schema` version on the invoice, a line or its unit price is `std.Malformed`. |
| `decode_usage_event` | `{ std.json.Bad, std.Malformed, std.Overflow, decimal.Inexact, weregild.usage.UsageError }` | JSON or exact quantity parse error; `UsageEvent.new` validation (`EmptyId`, `EmptyMetric`, `NonPositiveQuantity`); a missing, non-integer or unknown `schema` version is `std.Malformed`. |
| `decode_audit_entry` | `{ std.json.Bad, std.Malformed, merkle.Error }` | Oversized input (`> 4 MiB`) and a missing, non-integer or unknown `schema` version are `std.Malformed`; JSON error; digest fields not 64 valid hex digits. |
| `decode_aging_report` | `{ std.json.Bad, std.Malformed }` | Oversized input (`> 4 MiB`) is `std.Malformed`; JSON syntax/type error or a missing/extra field or a negative count is `std.json.Bad`; a missing, non-integer (a string `"1"` included) or unknown (`0`, `-1`, `2`, ...) `schema` version, a malformed `as_of`, a negative outstanding or total, an unknown/duplicate/reordered bucket label, a bucket sum different from `total_minor` or a wrong bucket count is `std.Malformed`. |
| `decode_reconciliation` | `{ std.json.Bad, std.Malformed }` | Oversized input (`> 4 MiB`) is `std.Malformed`; JSON syntax/type error or a missing/extra field is `std.json.Bad`; a missing, non-integer (a string `"1"` included) or unknown (`0`, `-1`, `2`, ...) `schema` version, an empty or duplicate settlement number, a negative gross, paid or unapplied amount, a paid amount above the gross or an outstanding amount that is not `gross_minor - paid_minor` is `std.Malformed`. |
| `decode_settled_journal` | `{ std.json.Bad, std.Malformed }` | Oversized input (`> 4 MiB`) is `std.Malformed`; JSON syntax/type error or a missing/extra field is `std.json.Bad`; a missing, non-integer (a string `"1"` included) or unknown (`0`, `-1`, `2`, ...) `schema` version, the `decode_reconciliation` settlement refusals, a negative fee, an empty or duplicate fee invoice number or a fee naming an invoice absent from the settlements is `std.Malformed`. |

Infallible: `encode_money`, `encode_line_item`, `encode_totals`, `encode_invoice`,
`encode_usage_event`, `encode_audit_entry`, `encode_aging_report`, `encode_reconciliation`, `encode_settled_journal` (each carries a `{ ... }` `ensures`).

### `weregild.billing`

| Function | `fails` | Triggers and notes |
|---|---|---|
| `draft_invoice` | `{ weregild.invoice.InvoiceError }` | Refused `add_line` while building the Draft (only possible if internal invariants were violated) — every added line is legal on a fresh Draft. |
| `invoice_doc` | `{ decimal.InvalidScale, std.Overflow }` | Totals and line nets overflow/scale. |
| `statement_doc` | `{ std.Malformed, decimal.InvalidScale }` | A control character (< 0x20 or 0x7F), an empty field or a field over its byte budget (customer 200, invoice number 64, bucket label 32), a malformed `as_of` date, or an ageing report whose buckets do not sum to `total_minor`; `decimal.InvalidScale` only for a custom currency whose minor units exceed 28. |
| `decode_statement` | `{ std.json.Bad, std.Malformed }` | JSON syntax/type error, a missing or extra field or a wrong field type is `std.json.Bad`; an input over 4 MiB, a missing, non-integer (a string `"1"` included) or unknown (`0`, `-1`, `2`, ...) `schema` version, an empty or over-200-byte customer, a control character (< 0x20 or 0x7F) in the customer or any line, a malformed `as_of` date or an unknown currency code is `std.Malformed`. |
| `settlement_statement_text` | none | Infallible: a settlement statement is a rendering of the journal's `Settlement` and `FeeRecord` rows with the EUR money format, a settlement with no fee record prints `0.00`, and the running totals saturate at the `i64` bounds instead of trapping. |
| `run` | `{ weregild.invoice.InvoiceError, decimal.InvalidScale, std.Overflow }` | `EmptyInvoice` (no lines), `MissingNumber` (empty number), or arithmetic overflow while issuing/totalling the invoice. A failed run records nothing in the book. |

Infallible: `derive_key`, `encode_statement` (which carries a `{ ... }` `ensures`), `settlement_statement_text`.

### `weregild.store` (credit ledger)

| Function | `fails` | Triggers and notes |
|---|---|---|
| `save_credit_ledger` | `{ std.sys.IoError, std.Malformed }` | Writes the `@credit` section; refuses a field over 64 KiB, a line over 128 KiB, a document over 16 MiB, a note without lines or a counter at `u64::MAX`. |
| `load_credit_ledger` | `{ std.sys.IoError, std.Malformed }` | Wrong stored currency code, missing/duplicated section, tampered view or note, duplicate journal key, view credited total disagreeing with its notes or a `u64::MAX` counter all fail `std.Malformed`. |

### `weregild.store` — other sections

| Function | `fails` | Triggers and notes |
|---|---|---|
| `save_invoice` | `{ std.sys.IoError, std.Malformed }` | I/O/write error; malformed invoice fields (e.g. invalid status text). |
| `load_invoice` | `{ std.sys.IoError, std.Malformed }` | Missing/unreadable file; missing header, wrong section/rows, malformed fields, or currency code mismatch against `cur`. |
| `save_events` | `{ std.sys.IoError, std.Malformed }` | I/O error; an event fails validation or has a malformed decimal. |
| `load_events` | `{ std.sys.IoError, std.Malformed }` | Missing/unreadable file; malformed section/rows, decimal/u64, invalid event. |
| `save_audit` | `{ std.sys.IoError, std.Malformed }` | I/O error; supplied audit chain does not verify before writing. |
| `append_audit` | `{ std.sys.IoError, std.Malformed, StoreError }` | I/O error; stored prefix does not match the supplied log; stored chain is `Tampered`. |
| `load_audit`, `load_audit_payloads`, `load_audit_checked` | `{ std.sys.IoError, std.Malformed, StoreError }` | Missing/unreadable/malformed file; stored chain fails re-derivation (`StoreError.Tampered`). |
| `verify_audit_file` | `{ std.sys.IoError, std.Malformed }` | Missing/unreadable/malformed file; returns `false` for a tampered chain. |
| `save_invoice_with_audit` | `{ std.sys.IoError, std.Malformed }` | I/O error; malformed invoice or unverifiable audit chain before writing. |

All store functions `needs { std.sys.Fs }`.

### `weregild.pdf` (write and layout)

| Function | `fails` | Triggers and notes |
|---|---|---|
| `bytes_to_str` | `{ std.Malformed }` | Bytes are not valid UTF-8. |

Infallible: `escape_pdf_text`, `text_page`, `text_pages`, `render_invoice`, `text_width`, `clip_text`,
`page_count_for_rows`, `layout_invoice`, and the `InvoiceDoc`/`InvoiceLine` constructors.

### `weregild.gates`

| Function | `fails` | Triggers and notes |
|---|---|---|
| `main` | `{ std.sys.IoError, std.Malformed }` | Cannot read/list a listed `.blood` file; exit `1` via `std.sys.Process.exit` when any forbidden token is found. With `--inv-map` it dispatches to `run_inv_map`, with `--api-coverage` to `run_api_coverage`, and with `--trap-audit` to `run_trap_audit`; a missing INV-id, uncovered public function, unreviewed trap site or stale allowlist entry exits `1`. |
| `run_inv_map` | `{ std.sys.IoError, std.Malformed }` | Cannot read/list a root; `std.sys.Stdio.write_out` failure; returns `1` (does not fail) when a test is missing an INV-id; `needs { std.sys.Fs, std.sys.Stdio }`. |
| `run_api_coverage` | `{ std.sys.IoError, std.Malformed }` | Cannot read/list a root; returns `1` when a public function is uncovered or an entry is stale; `needs { std.sys.Fs, std.sys.Stdio }`. |
| `run_trap_audit` | `{ std.sys.IoError, std.Malformed }` | Cannot read/list a root or the allowlist; malformed allowlist rows; returns `1` for any unreviewed site, stale entry or parse error; `needs { std.sys.Fs, std.sys.Stdio }`. |

Infallible: `scan`, `tokenize`, `scan_tests`, `is_inv_id`, `scan_public_fns`, `parse_api_table`, `check_api_coverage`, `is_trap_cast`, `is_trap_keyword`, `is_trap_kind`, `scan_trap_sites`, `parse_trap_allowlist`, `audit_trap_sites`.

### `weregild.fuzz`

| Function | `fails` | Triggers and notes |
|---|---|---|
| `main` | none declared; returns `u8` | `needs { std.sys.Env, std.sys.Fs, std.sys.Clock, std.sys.Stdio }`; catches a campaign error internally, prints a diagnosis to stderr and returns `1`; also returns `1` when the work dir cannot be created or the evidence/output cannot be written. |

`weregild.fuzz` targets implement `coag.campaign.Target` and report invariant violations
through `verify.FailureId` in suite `weregild.fuzz`; the targets themselves are infallible.

### `weregild.model`

The reference model functions fail only on arithmetic overflow or malformed numeric text
(`std.Overflow`, `std.Malformed`), matching their integer limit helpers; they are test and
differential evidence, not part of the production edge.

### `weregild.gates` INV-id scanner details

`scan` returns every forbidden identifier in source order; `tokenize` and `scan_tests` are
token-level lexers used to map `test "..."` declarations to `WER-xx` ids. They raise no
errors and never execute scanned source. `main` exits `1` on any finding; the normal gate
prints `G0 no-float: OK (<n> files scanned)`, the INV gate prints `INV-id gate: OK
(<n> tests scanned)` or lists each missing test as `INV-id missing: <file>: <title> (line
<n>)`, the API gate prints `API coverage gate: OK (...)` or diagnostics, and the trap-audit
gate prints `trap audit gate: OK (<n> sites, <n> allowlisted, 0 unreviewed, 0 stale)` or
lists unreviewed sites and stale allowlist rows.

### `weregild.cli`

`main` returns the process exit status `u8` (no `fails` declaration; `needs { std.sys.Env,
std.sys.Stdio, std.sys.Fs }`). It catches `std.sys.IoError` -> `1`, other aorte errors ->
`cli.report`; `tax`/`fx` input errors print a diagnostic line on stdout and return `1`;
invoice writes return `1` only on I/O failure. See the CLI table below.

## Handling guide

### Patterns

```blood
// 1. Propagate: list the errors in the caller's flat fails set.
fn parse_amount(text: str) -> weregild.money.Money<weregild.currency.EUR> fails {
    std.Malformed, std.Overflow, decimal.InvalidScale, decimal.Inexact,
} {
    weregild.money.Money.parse(text, move weregild.currency.EUR {})?
}

// 2. Fallback: use ?? when a safe default exists.
let zero = weregild.money.Money.parse(text, move weregild.currency.EUR {})
    ?? weregild.money.Money.zero(move weregild.currency.EUR {})

// 3. Handle specific errors and propagate the rest.
let net = try {
    weregild.money.Money.parse(text, move weregild.currency.EUR {})?
} catch {
    decimal.Inexact { .. } => report_and_use_zero(),
    std.Malformed { .. } => report_and_use_zero(),
    e => fail e,
}

// 4. Match typed library errors.
let result = try {
    inv.issue()?
} catch {
    weregild.invoice.InvoiceError.EmptyInvoice => report("add a line first"),
    weregild.invoice.InvoiceError.MissingNumber => report("set a number"),
    weregild.invoice.InvoiceError.InvalidTransition { from, to } => report("bad state"),
    weregild.invoice.InvoiceError.NotIssued => report("pay needs an issued invoice"),
    weregild.invoice.InvoiceError.AlreadyPaid => report("already paid"),
}
```

`?` only compiles when the caller's `fails` set covers the callee's error type; otherwise
catch it. Type `std` errors match `E { .. }`; empty structs can be matched as `E { .. }` or
`E {}`. Because all sets are flat, the union of the errors you can hit should be declared
exactly — no error is implicitly wrapped.

### By situation

- **User-supplied amount text** (`Money.parse`): treat `std.Malformed` and `decimal.Inexact`
  as a 400-style input error ("not an amount" / "too many decimals"); `std.Overflow` and
  `decimal.InvalidScale` as range errors. Never round implicitly at parse time; if a caller
  wants rounding, use `Money.from_decimal` with an explicit `decimal.Rounding`.
- **Arithmetic**: any `std.Overflow` / `std.DivByZero` / `decimal.InvalidScale` from
  `Money.*`, `tax.*`, `proration.*`, `usage.rate/charge*`, `fx.*` means the calculation was
  refused exactly; surface it as a rejected operation, do not retry with floats.
- **Tax selection** (`tax.apply`): either pre-check the rate with
  `weregild.vat.rule_for(country, category)` (or `oss_rule_for` for OSS B2C) and handle
  `.None` explicitly, or catch `weregild.vat.NoSuchRate { country, category }` and choose a
  policy (e.g. reject the sale, use `.Zero`/`.Exempt` category, or pick a valid treatment
  such as `IntraEuB2BReverseCharge` / `ExportZeroRated` / `Exempt`, which charge zero and
  keep their tag). Never silently replace a missing rate with 0%.
- **Invoice lifecycle** (`Invoice.add_line` / `issue` / `pay` / `void`): match the table
  above. `EmptyInvoice`/`MissingNumber` are pre-issue validation; `NotIssued`/`AlreadyPaid`
  mean the caller's requested action is out of sequence; `InvalidTransition { from, to }`
  carries the full context. Since transitions return new invoices, a failure leaves the old
  value untouched.
- **Idempotent command** (`InvoiceBook.apply`): `Outcome.Replayed` is success, not an error —
  return the recorded invoice; check `Outcome.is_replayed()` or match the variant if you need
  to distinguish first application from replay. `InvoiceError` means the book's current
  invoice refused the command; no key is recorded, so the same key can be retried once the
  invoice state is fixed.
- **Usage events** (`UsageEvent.new` / `ingest`): `UsageError` is a malformed input;
  `Ingest.Accepted` is stored; `Ingest.Duplicate` is a safe replay; `Ingest.Conflict` is an
  integrity problem (same id, different payload) — keep the original and alert, do not
  overwrite.
- **Proration**: `Cycle.new`/`Plan.new` reject inverted cycles and non-positive periods;
  `prorate` rejects negative days (`std.Malformed`) and zero total days (`std.DivByZero`).
  `cancel_at` and `change_plan` clamp to the cycle, so a day outside the cycle is not an
  error (before start = full cycle, at/after end = zero).
- **FX**: an unknown or wrong-case code fails `std.Malformed`; check `FxTable.lookup` first
  if you want to report the offending code. `eur_per_unit` can only fail `std.DivByZero` for
  a caller-built zero `FxRate` (the bundled table is positive).
- **Audit**: `verify`/`verify_chain` returning `false` means the chain was tampered with or
  the entries/payloads no longer match; `verify_inclusion` returning `false` covers a wrong
  index, wrong head, malformed proof or any merkle error. None of these raise; check the
  boolean.
- **PDF**: `render_invoice` / `text_page` are infallible; `bytes_to_str` fails
  `std.Malformed` only when handed non-UTF-8 bytes (PDFs produced here are ASCII, except
  UTF-8 text emitted verbatim by the writer; see `docs/SECURITY.md`).
- **Wire codecs**: treat `std.json.Bad` as a 400-style syntax/type error,
  `WireError.CurrencyMismatch` as "this document is not in currency `C`" (validate against
  the expected currency before decoding any amounts), `WireError.InvalidStatus` as an
  unknown invoice state, and `decimal.Inexact` as an over-precision amount. Do not retry a
  decode with a different marker unless you actually intend to convert currencies through
  `weregild.fx`.
- **Billing run**: `InvoiceError.EmptyInvoice` / `MissingNumber` are request-validation
  failures; a failed `billing.run` records no key and can be retried after the request is
  fixed. Replay is success: inspect `Outcome.is_replayed()` and use the returned invoice,
  totals, audit and PDF.
- **Store**: `std.sys.IoError` means the file could not be read/written; `std.Malformed`
  means the stored document or the input document has an invalid structure or currency
  mismatch; `StoreError.Tampered` means the stored audit section does not re-derive from
  its payloads (treat as an integrity alert, do not overwrite). `verify_audit_file` returns
  `false` instead of `Tampered`; `append_audit` refuses a diverging prefix as
  `std.Malformed` without rewriting the file.
- **Gates and fuzz**: `weregild.gates.main` returns a process exit status; `1` means a G0
  token finding or a missing INV-id. `weregild.fuzz.main` returns `1` after printing a
  diagnosis on stderr for a campaign/work-dir/evidence failure; target invariant violations
  are reported in the campaign JSON (`failures`, `witness_token`) rather than as a typed
  failure. Both are repository tooling, not library error surfaces.

### CLI error reporting

`weregild.cli` catches the library errors at the edge, prints a single diagnostic line on
stdout and exits `1` for any invalid input. `0` means success. aorte usage/parse failures
(no argument, unknown subcommand/flag, missing flag value) go through `cli.report` and exit
`2` in the measured binary (`tools/cli_adversarial.sh` pins this), and an I/O error (for
example an unwritable `--out` path) also exits `1`. Diagnostics that echo caller arguments
pass them through `echo_arg`: control characters (< 0x20, 0x7F) are rendered as `?` and
the echo is truncated to 64 characters plus `...`.

| Subcommand | Condition / caught error | Printed message |
|---|---|---|
| `tax` | unknown country code | `tax error: unknown country code '<c>' (expected an EU-27 code such as DE, FR, IT)` |
| `tax` | unknown category | `tax error: unknown VAT category '<k>' (expected standard, reduced, super_reduced, parking, zero or exempt)` |
| `tax` | `std.Malformed` from `Money.parse` | `tax error: invalid net amount '<net>' (expected a decimal such as 100.00)` |
| `tax` | `decimal.Inexact` | `tax error: net amount has too many fraction digits '<net>' (EUR has 2)` |
| `tax` | `decimal.InvalidScale` | `tax error: invalid decimal scale '<net>'` |
| `tax` | `std.Overflow` from `Money.parse` | `tax error: net amount out of range '<net>'` |
| `tax` | no rate for the country/category | `tax error: no VAT rate for country '<c>' category '<k>'` |
| `tax` | `decimal.InvalidScale` from `tax.breakdown` | `tax error: invalid decimal scale '<net>'` |
| `tax` | `std.Overflow` from `tax.breakdown` | `tax error: tax computation out of range '<net>'` |
| `fx` | unknown source currency | `fx error: unknown source currency code '<from>'` |
| `fx` | unknown target currency | `fx error: unknown target currency code '<to>'` |
| `fx` | `std.Malformed` (unparseable amount) | `fx error: invalid amount '<amount>'` |
| `fx` | `decimal.Inexact` | `fx error: amount has too many fraction digits '<amount>'` |
| `fx` | `decimal.InvalidScale` | `fx error: invalid decimal scale '<amount>'` |
| `fx` | `std.DivByZero` | `fx error: zero exchange rate` |
| `fx` | `std.Overflow` | `fx error: amount out of range '<amount>'` |
| `invoice` | `std.sys.IoError` (e.g. unwritable `--out`; write is atomic) | process exits `1` |
| `settlement` | missing or unreadable `--journal` file | `settlement error: cannot read settled journal '<path>'` |
| `settlement` | journal the loader refuses (`std.Malformed`: corrupt, truncated, foreign currency) | `settlement error: corrupt settled journal '<path>'` |
| `settlement` | `--out` write failed (`std.sys.IoError`; write is atomic) | `settlement error: cannot write settlement statement '<path>'` |
| `settlement` | no `--journal` given | aorte usage error, exit `2` |

Example handling from a shell caller: check the process exit status first; on failure the
`tax error:`/`fx error:` line on stdout names the input that was rejected.

## Wave 9–10 boundary evidence

The W9 financial edge suite (`weregild/financial_edge_tests.blood`, 17 tests) and the W10
adversarial edge suite (`weregild/adversarial_edge_tests.blood`, 12 tests) re-exercise the
declared error surfaces at the extreme boundaries; no `fails` set changed.

- **96-bit `Decimal` boundary** (`adv 96-bit boundary *`, WER-09/WER-06): `add`, `sub`,
  `scale_by`, `mul` and `div` at `±792281625142643375935439503.35` EUR (and the zero-decimal
  JPY boundary) fail `std.Overflow` on magnitude growth in both signs instead of wrapping;
  `max / 0` fails `std.DivByZero`; `max + min` and `max - max` yield exact zero.
- **Proration day-count validation** (`q3 proration refuses invalid day counts and zero
  period`, WER-12/WER-17): `total_days == 0` fails `std.DivByZero`; negative kept days and
  negative total days fail `std.Malformed`.
- **Wire large / deeply nested inputs** (`adv wire deeply nested arrays rejected without
  trap`, `adv wire 1MiB strings rejected by declared error`, WER-15): 1000-deep arrays or
  objects, a 1 MiB garbage string, a 1 MiB amount and a 1 MiB quantity all fail a declared
  error (`std.json.Bad`, `WireError.*`, `std.Malformed`, `std.Overflow`, `decimal.*`) with
  no trap; a valid `EUR 12.34` document still decodes next to them.
- **Invoice / billing / store at scale** (`adv invoice with 1000 lines totals exact`,
  `billing edge 200-line run ...`, `billing q3 ...`, `store scale ...`, WER-01/WER-19/WER-26):
  1000-line invoice totals, 200-line billing run, 50 mixed VAT lines and 200/500-store
  round-trips either succeed with exact conserved totals or hit their existing declared
  error surfaces; no new error variant was introduced.
- Every new test cites its INV-id; the mapping is in `proof/INV_MAP.md`, and the
  invariant/artifact audit is `proof/TIER_AUDIT.md`.

## Wave 13 boundary evidence

The wave 13 hardening (WER-15/WER-17/WER-26) added adversarial tests in
`weregild/wire_adversarial_tests.blood` and `weregild.store/store_adversarial_tests.blood`:

- **Wire decoder cap** (WER-15/WER-17): payloads just over `MAX_DECODE_BYTES` (4 MiB) are
  refused with `std.Malformed` across all six decoders (`decode_money`, `decode_line_item`,
  `decode_totals`, `decode_invoice`, `decode_usage_event`, `decode_audit_entry`), while a
  valid line item under the cap still decodes. `decode_audit_entry` now declares
  `std.Malformed` in its `fails` set.
- **Store size and count bounds** (WER-26/WER-17): documents over 16 MiB, lines over
  128 KiB, escaped fields over 64 KiB and declared `LINES`/`COUNT` values up to
  `u64::MAX` fail `std.Malformed` without overflow or trap; a failed oversized save leaves
  the prior target untouched.
- **CLI diagnostics and atomic output** (WER-17): control characters in echoed arguments
  become `?` and echoes are capped at 64 characters; `invoice --out` writes through
  `std.sys.Fs.write_atomic`.

## Proof-first error discipline

Errors are part of the invariant surface, not an afterthought:

- `SPEC.md` fixes the semantics and `inv.toml` records which invariant each failure surface
  belongs to (for example WER-08 "parse is total and exact", WER-12 "proration bounds and
  declared failures", WER-15 "wire round-trip and refusal of mismatched currency /
  sub-minor digits", WER-17 "totality: no trap on bad input"). Every fallible public
  function declares a flat `fails { ... }` set; the error model above is the human-readable
  index of those sets.
- The tier ladder explains the evidence behind each claim: T0 construction or a type
  theorem (currency markers, private `Money` fields, typed invoice states, linear
  `OneShotKey`), T1 `ensures` contracts (`docs/CONTRACTS.md`), T2 bounded exhaustive /
  model-checking against `weregild.model`, T3 algebraic lemmas (`docs/LEMMAS.md`, paper
  only), and T4 justified residue (`weregild/fuzz_tests.blood` and `weregild.fuzz`).
- A bad-input table in the tests (`docs/TRAP_AUDIT.md`, WER-17) and the trap audit show
  that every reachable failure returns a declared error instead of a bounds-check or
  arithmetic trap; the audit has no open sites. `PROOF_HOLES.md` lists the dependency
  assumptions (H-01 `decimal`, H-02 `merkle`, H-07 scale bound, H-10 toolchain) that the
  error guarantees inherit.
- Every test that asserts an error path cites its INV-id; the INV-id gate
  (`weregild.gates.main -- --inv-map`) keeps the test-to-invariant map at zero missing.
  When a new failure is added, add its INV-id, its test and its entry here together.
