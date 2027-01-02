# weregild — public API reference

Source-derived reference for weregild `0.1.1` on Blood `0.0.30`. Everything listed here is
`pub` in the workspace; private helpers are omitted. Signatures, `fails` sets and `needs`
sets are copied from the source at the WAVE 21 snapshot (refreshed for the W9 API-coverage
gate surface, the WAVE 13 wire/store/CLI hardening, WAVE 18 book persistence and the
WAVE 20-21 audit anchor); `ensures` contracts are summarised
(see [CONTRACTS.md](CONTRACTS.md) for the full clauses). The 228 public functions of
package `weregild` are mapped to INV-ids in `proof/API_COVERAGE.md`.

Conventions used below:

- `C`, `C1`, `C2` stand for a currency marker with the exact bound
  `C: weregild.currency.Currency + std.Copy` (spelled out in the source).
- Methods are written in their declaration form (`Money.add(a, b)`); Blood also lets the
  first parameter be written as a method call (`a.add(b)`).
- `fails { ... }` lists are flat and exact, as declared in the source. See
  [ERRORS.md](ERRORS.md) for what each error means and how to handle it.
- A `needs { ... }` set marks a capability-bearing edge. The library package `weregild` is
  pure (`caps: []`, no `needs`, no I/O). `weregild.model`, `weregild.pdf` and
  `weregild.billing` are also pure. `weregild.store` needs `.Fs` and `.Clock`, `weregild.cli` needs
  `.Env, .Fs, .Process, .Stdio, .Tty`, `weregild.gates` needs `.Fs, .Env, .Stdio,
  .Process`, and `weregild.fuzz` needs `.Clock, .Env, .Fs, .Scheduler, .Stdio` plus its
  coag dependency's caps.
- Amounts are `decimal.Decimal` based. Rounding is always an explicit
  `decimal.Rounding` variant: `.HalfEven`, `.HalfAwayFromZero`, `.HalfTowardZero`,
  `.TowardZero`, `.AwayFromZero`, `.Ceiling`, `.Floor`.
- T1 contracts (`ensures { r => ... }`) are part of the published signature: callers see
  them in the toolchain and may rely on them, but they are not runtime exceptions on valid
  implementations. The contract summary in each section names the functions that carry one.

| Module (file) | Package | Namespace |
|---|---|---|
| `weregild.currency` (`weregild/currency.blood`) | `weregild` | `weregild.currency` |
| `weregild.money` (`weregild/money.blood`) | `weregild` | `weregild.money` |
| `weregild.vat` (`weregild/vat.blood`) | `weregild` | `weregild.vat` |
| `weregild.tax` (`weregild/tax.blood`) | `weregild` | `weregild.tax` |
| `weregild.invoice` (`weregild/invoice.blood`) | `weregild` | `weregild.invoice` |
| `weregild.credit` (`weregild/credit.blood`) | `weregild` | `weregild.credit` |
| `weregild.einvoice` (`weregild/einvoice.blood`) | `weregild` | `weregild.einvoice` |
| `weregild.typed_invoice` (`weregild/typed_invoice.blood`) | `weregild` | `weregild.typed_invoice` |
| `weregild.subscription` (`weregild/subscription.blood`) | `weregild` | `weregild.subscription` |
| `weregild.proration` (`weregild/proration.blood`) | `weregild` | `weregild.proration` |
| `weregild.usage` (`weregild/usage.blood`) | `weregild` | `weregild.usage` |
| `weregild.fx` (`weregild/fx.blood`) | `weregild` | `weregild.fx` |
| `weregild.format` (`weregild/format.blood`) | `weregild` | `weregild.format` |
| `weregild.audit` (`weregild/audit.blood`) | `weregild` | `weregild` |
| `weregild.anchor` (`weregild/anchor.blood`) | `weregild` | `weregild` |
| `weregild.wire` (`weregild/wire.blood`) | `weregild` | `weregild.wire` |
| `weregild.pdf` (`weregild.pdf/write.blood`, `layout.blood`) | `weregild.pdf` | `weregild.pdf` |
| `weregild.billing` (`weregild.billing/billing.blood`) | `weregild.billing` | `weregild.billing` |
| `weregild.store` (`weregild.store/store.blood`) | `weregild.store` | `weregild.store` |
| `weregild.gates` (`weregild.gates/main.blood`, `invmap.blood`, `api_coverage.blood`, `trap_audit.blood`) | `weregild.gates` | `weregild.gates` |
| `weregild.fuzz` (`weregild.fuzz/main.blood`) | `weregild.fuzz` | `weregild.fuzz` |
| `weregild.model` (`weregild.model/model.blood`) | `weregild.model` | `weregild.model` |
| `weregild.cli` (`weregild.cli/main.blood`) | `weregild.cli` | `weregild.cli` |

Facade: `weregild.VERSION: str = "0.1.1"` (`weregild/weregild.blood`).

---

## weregild.currency

ISO 4217 currency metadata as zero-sized marker types, so `Money<C>` cannot be combined with
another currency at compile time.

### Trait

```blood
pub trait Currency {
    fn code(c: Self) -> str
    fn minor_units(c: Self) -> u8
    fn symbol(c: Self) -> str
}
```

### Marker types

27 zero-sized types, all `@derive(Copy)` and each implementing `Currency`:

```blood
pub struct AED {}
pub struct AUD {}
pub struct BGN {}
pub struct BRL {}
pub struct CAD {}
pub struct CHF {}
pub struct CNY {}
pub struct CZK {}
pub struct DKK {}
pub struct EUR {}
pub struct GBP {}
pub struct HUF {}
pub struct INR {}
pub struct ISK {}
pub struct JPY {}
pub struct KRW {}
pub struct KWD {}
pub struct MXN {}
pub struct NOK {}
pub struct NZD {}
pub struct PLN {}
pub struct RON {}
pub struct SEK {}
pub struct SGD {}
pub struct TRY {}
pub struct USD {}
pub struct ZAR {}
```

| Code | Minor units | Symbol | Code | Minor units | Symbol |
|---|---|---|---|---|---|
| AED | 2 | `د.إ` | ISK | 0 | `kr` |
| AUD | 2 | `A$` | JPY | 0 | `¥` |
| BGN | 2 | `лв` | KRW | 0 | `₩` |
| BRL | 2 | `R$` | KWD | 3 | `د.ك` |
| CAD | 2 | `C$` | MXN | 2 | `MX$` |
| CHF | 2 | `CHF` | NOK | 2 | `kr` |
| CNY | 2 | `¥` | NZD | 2 | `NZ$` |
| CZK | 2 | `Kč` | PLN | 2 | `zł` |
| DKK | 2 | `kr` | RON | 2 | `lei` |
| EUR | 2 | `€` | SEK | 2 | `kr` |
| GBP | 2 | `£` | SGD | 2 | `S$` |
| HUF | 2 | `Ft` | TRY | 2 | `₺` |
| INR | 2 | `₹` | USD | 2 | `$` |
| | | | ZAR | 2 | `R` |

### Functions

| Signature | Meaning |
|---|---|
| `pub fn known_code(code: str) -> bool` | True when `code` is exactly one of the 27 marker ISO 4217 codes (case-sensitive); false for lowercase, unknown and empty strings. |
| `pub fn minor_units_of(code: str) -> Option<u8>` | Minor-unit decimal places of a marker code (read from the marker: `2` for `EUR`, `0` for `JPY`, `3` for `KWD`); `.None` for an unknown code. This is the one code table. |

Markers are passed with `move`, e.g. `Money.from_minor(1234i64, move weregild.currency.EUR {})`.

---

## weregild.money

`Money<C>` is an exact decimal amount in one currency. Its `amount` is always stored at the
currency's minor-unit scale (`EUR` 2, `JPY` 0, `KWD` 3), so every value is a whole number of
minor units and equality is exact. Fields are private; use the accessors and constructors.

```blood
@derive(Copy)
pub struct Money<C> {
    amount: decimal.Decimal,   // private
    cur: C,                    // private
}
```

T1 contracts: `Money.minor` ensures the sign/minor-unit relation, and the arithmetic
functions (`add`, `sub`, `neg`, `abs`, `scale_by`, `mul`, `div`) carry `ensures` clauses
covering the scale invariant and the algebraic identities (`factor 0/1/-1`, `quantity 1`,
`divisor 1`, the specified `net = n + t` relation for the `dec_add_eq` helper). See
[CONTRACTS.md](CONTRACTS.md).

### Constructors

| Signature | Description |
|---|---|
| `pub fn Money.zero<C>(move cur: C) -> Money<C>` | Zero in currency `C`. |
| `pub fn Money.from_minor<C>(minor: i64, move cur: C) -> Money<C> fails { decimal.InvalidScale }` | Builds an amount from minor units (`from_minor(1234, EUR)` is EUR 12.34). |
| `pub fn Money.from_major<C>(major: i64, move cur: C) -> Money<C> fails { decimal.InvalidScale, std.Overflow }` | Builds an amount from whole major units (`from_major(12, EUR)` is EUR 12.00); rescales HalfEven. |
| `pub fn Money.from_decimal<C>(value: decimal.Decimal, move cur: C, rounding: decimal.Rounding) -> Money<C> fails { decimal.InvalidScale, std.Overflow }` | Quantizes an arbitrary decimal into the currency's minor units with the given rounding. |
| `pub fn Money.parse<C>(text: str, move cur: C) -> Money<C> fails { std.Malformed, std.Overflow, decimal.InvalidScale, decimal.Inexact }` | Parses a plain decimal string (`"12.34"`, `"-0.05"`, `"1e3"`); digits beyond the currency's minor unit are refused (`decimal.Inexact`), never rounded. |

### Accessors

| Signature | Description |
|---|---|
| `pub fn Money.amount<C>(m: Money<C>) -> decimal.Decimal` | Underlying exact decimal at the currency's minor-unit scale. |
| `pub fn Money.minor_units<C>(m: Money<C>) -> u8` | Number of minor-unit decimal places of the currency. |
| `pub fn Money.currency_code<C>(m: Money<C>) -> str` | ISO 4217 code of the currency. |
| `pub fn Money.symbol<C>(m: Money<C>) -> str` | Conventional symbol of the currency. |
| `pub fn Money.minor<C>(m: Money<C>) -> i64 fails { std.Overflow }` | The amount as a signed count of minor units (cents); fails `std.Overflow` when it does not fit in `i64`. |
| `pub fn Money.format<C>(m: Money<C>) -> str` | Canonical text form used in ledgers and PDFs: `"EUR 12.34"`. |
| `pub fn Money.write<C>(m: Money<C>, mut out: std.bytes.Bytes)` | Appends the canonical text form (`"EUR 12.34"`) to `out`; the appended bytes equal `Money.format(m)`. |

### Arithmetic and aggregation

| Signature | Description |
|---|---|
| `pub fn Money.add<C>(a: Money<C>, b: Money<C>) -> Money<C> fails { decimal.InvalidScale, std.Overflow }` | Addition in the same currency (checked). |
| `pub fn Money.sub<C>(a: Money<C>, b: Money<C>) -> Money<C> fails { decimal.InvalidScale, std.Overflow }` | Subtraction in the same currency (checked). |
| `pub fn Money.neg<C>(a: Money<C>) -> Money<C>` | Additive inverse; preserves scale and currency. |
| `pub fn Money.abs<C>(a: Money<C>) -> Money<C>` | Absolute value; preserves scale and currency. |
| `pub fn Money.scale_by<C>(a: Money<C>, factor: i64) -> Money<C> fails { decimal.InvalidScale, std.Overflow }` | Multiplies by an exact integer factor (negative factors flip the sign). |
| `pub fn Money.mul<C>(a: Money<C>, quantity: decimal.Decimal, rounding: decimal.Rounding) -> Money<C> fails { decimal.InvalidScale, std.Overflow }` | Multiplies by a decimal quantity, rounding once directly into the minor unit. |
| `pub fn Money.div<C>(a: Money<C>, divisor: decimal.Decimal, rounding: decimal.Rounding) -> Money<C> fails { decimal.InvalidScale, std.DivByZero, std.Overflow }` | Divides by a decimal divisor, rounding once directly into the minor unit. |
| `pub fn Money.allocate<C>(a: Money<C>, weights: [u64]) -> Vec<Money<C>> fails { decimal.InvalidScale, std.Malformed, decimal.Inexact, std.Overflow }` | Penny-exact largest-remainder allocation across `weights`; shares always sum to `a`. |
| `pub fn Money.sum<C>(xs: [Money<C>], move cur: C) -> Money<C> fails { decimal.InvalidScale, std.Overflow }` | Sums a slice of same-currency amounts (empty slice is zero in `cur`). |

### Comparison and predicates

| Signature | Description |
|---|---|
| `pub fn Money.cmp<C>(a: Money<C>, b: Money<C>) -> Ordering` | Value comparison of two amounts in the same currency. |
| `pub fn Money.lt<C>(a: Money<C>, b: Money<C>) -> bool` | Strictly less than. |
| `pub fn Money.le<C>(a: Money<C>, b: Money<C>) -> bool` | Less than or equal. |
| `pub fn Money.gt<C>(a: Money<C>, b: Money<C>) -> bool` | Strictly greater than. |
| `pub fn Money.ge<C>(a: Money<C>, b: Money<C>) -> bool` | Greater than or equal. |
| `pub fn Money.min<C>(a: Money<C>, b: Money<C>) -> Money<C>` | Smaller of two amounts. |
| `pub fn Money.max<C>(a: Money<C>, b: Money<C>) -> Money<C>` | Larger of two amounts. |
| `pub fn Money.is_zero<C>(m: Money<C>) -> bool` | True when the amount is exactly zero. |
| `pub fn Money.is_negative<C>(m: Money<C>) -> bool` | True when the amount is negative. |
| `pub fn Money.is_positive<C>(m: Money<C>) -> bool` | True when the amount is positive. |
| `pub fn Money.exact_eq<C>(a: Money<C>, b: Money<C>) -> bool` | Exact equality within the same currency (currency code and scale-equal decimal). |

---

## weregild.vat

Compile-time EU-27 VAT rules. Rates are integer basis points (`1% = 100 bps`), never floats.

```blood
@derive(Copy, Eq, std.Show)
pub enum EuCountry {
    AT, BE, BG, CY, CZ, DE, DK, EE, EL, ES, FI, FR, HR, HU,
    IE, IT, LT, LU, LV, MT, NL, PL, PT, RO, SE, SI, SK
}

@derive(Copy, Eq, std.Show)
pub struct VatRate { pub bps: u32 }

pub const VatRate.ZERO: VatRate = VatRate { bps: 0u32 }

@derive(Copy, Eq, std.Show)
pub enum VatCategory { Standard, Reduced, SuperReduced, Parking, Zero, Exempt }

@derive(Copy, Eq, std.Show)
pub enum VatTreatment {
    DomesticTaxable,
    IntraEuB2BReverseCharge,
    IntraEuB2C,
    ExportZeroRated,
    Exempt,
}

pub struct CountryVat {
    pub country: EuCountry
    pub code: str
    pub name: str
    pub standard_bps: u32
    pub reduced_bps: u32
    pub super_reduced_bps: u32
    pub parking_bps: u32
}

pub const EU27: [CountryVat; 27] = [ ... ]   // 27 rows, rates as of December 2026

@derive(Copy, std.Eq, std.Show)
pub struct NoSuchRate {
    pub country: EuCountry
    pub category: VatCategory
}
```

`0` in `reduced_bps`, `super_reduced_bps` or `parking_bps` means that member state has no
rate of that kind; `standard_bps` is always non-zero. Greece uses the member-state code `EL`.

| Signature | Description |
|---|---|
| `pub fn VatRate.from_bps(bps: u32) -> VatRate` | Builds a rate from basis points. |
| `pub fn VatRate.bps(r: VatRate) -> u32` | Rate in basis points. |
| `pub fn VatRate.decimal(r: VatRate) -> decimal.Decimal` | Exact decimal form of the rate, scale 2 (`2000 bps` -> `20.00`). |
| `pub fn VatRate.text(r: VatRate) -> str` | Canonical text form of the rate (`"20.00"`). |
| `pub fn code_of(country: EuCountry) -> str` | ISO-like VAT country code of a member state (`"FR"`, `"EL"`). |
| `pub fn name_of(country: EuCountry) -> str` | English name of a member state (`"France"`). |
| `pub fn row_valid(row: view CountryVat) -> bool` | Row invariant: code/name agree with `code_of`/`name_of`; standard rate in `1..=5000` bps; optional rates at most standard; super-reduced never above reduced. |
| `pub fn table_valid(table: [CountryVat]) -> bool` | Table invariant: length 27, every row valid, country codes and countries unique. |
| `pub fn eu27_table() -> [CountryVat; 27]` | EU-27 table accessor; T1 `ensures` that `table_valid(result)` holds. |
| `pub fn row_for(country: EuCountry) -> Option<CountryVat>` | Table row for a member state; T1 `ensures` that the result is `.Some` for every `EuCountry`. |
| `pub fn rule_for(country: EuCountry, category: VatCategory) -> Option<VatRate>` | Compile-time rate for a supply in `country`; `.None` when that member state has no rate of that kind. |
| `pub fn oss_rule_for(destination: EuCountry, category: VatCategory) -> Option<VatRate>` | Destination-principle rate for cross-border EU B2C (OSS): the customer's member state rate. |
| `pub fn effective_rate(country: EuCountry, category: VatCategory, treatment: VatTreatment) -> Option<VatRate>` | Rate that governs a supply: reverse charge, export and exemption are zero-rated; otherwise the member state rate. |

---

## weregild.tax

Exact VAT arithmetic over `Money<C>`, rounding once into the currency's minor unit.

```blood
@derive(Copy)
pub struct TaxBreakdown<C> {
    pub net: weregild.money.Money<C>
    pub tax: weregild.money.Money<C>
    pub gross: weregild.money.Money<C>
}

@derive(Copy)
pub struct Taxed<C> {
    pub net: weregild.money.Money<C>
    pub tax: weregild.money.Money<C>
    pub gross: weregild.money.Money<C>
    pub rate: weregild.vat.VatRate
    pub treatment: weregild.vat.VatTreatment
}
```

T1 contracts: `tax_on`, `tax_from_gross`, `breakdown` and `apply` each `ensures` the
minor-unit scale and the non-negativity/zero-rate properties; `breakdown` also ensures
`net` is preserved and `gross = net + tax`; `apply` also ensures the treatment tag is
preserved and reverse-charge / export / exempt produce zero tax at zero rate.

| Signature | Description |
|---|---|
| `pub fn tax_on<C>(net: weregild.money.Money<C>, rate: weregild.vat.VatRate, rounding: decimal.Rounding) -> weregild.money.Money<C> fails { decimal.InvalidScale, std.Overflow }` | VAT on a net amount: `net * bps / 10000`, exact, rounded once into minor units. |
| `pub fn tax_from_gross<C>(gross: weregild.money.Money<C>, rate: weregild.vat.VatRate, rounding: decimal.Rounding) -> weregild.money.Money<C> fails { decimal.InvalidScale, std.Overflow }` | VAT contained in a gross amount: `gross * bps / (10000 + bps)`, exact, rounded once. |
| `pub fn breakdown<C>(net: weregild.money.Money<C>, rate: weregild.vat.VatRate, rounding: decimal.Rounding) -> TaxBreakdown<C> fails { decimal.InvalidScale, std.Overflow }` | Splits a net amount into net, tax and gross (`gross = net + tax`). |
| `pub fn apply<C>(net: weregild.money.Money<C>, country: weregild.vat.EuCountry, category: weregild.vat.VatCategory, treatment: weregild.vat.VatTreatment, rounding: decimal.Rounding) -> Taxed<C> fails { decimal.InvalidScale, std.Overflow, weregild.vat.NoSuchRate }` | Applies a VAT treatment: reverse charge/export/exemption charge zero and keep the tag; domestic and intra-EU B2C use the member state rate. |

---

## weregild.invoice

Typed invoice lifecycle on top of `Money<C>`, with penny-exact totals, an idempotent
`InvoiceBook`, sequential numbering and a linear single-use key.

```blood
@derive(Copy, Eq, Show)
pub enum InvoiceStatus { Draft, Issued, Paid, Void }

@derive(Copy, Eq, Show)
pub enum InvoiceError {
    InvalidTransition { from: InvoiceStatus, to: InvoiceStatus }
    NotIssued
    AlreadyPaid
    EmptyInvoice
    MissingNumber
}

pub struct LineItem<C: weregild.currency.Currency + std.Copy> {
    pub description: str
    pub quantity: decimal.Decimal
    pub unit_price: weregild.money.Money<C>
    pub vat_bps: u32
}

pub struct Invoice<C: weregild.currency.Currency + std.Copy> {
    pub number: str
    pub status: InvoiceStatus
    pub lines: Vec<LineItem<C>>
    pub cur: C
}

@derive(Copy)
pub struct Totals<C: weregild.currency.Currency + std.Copy> {
    pub subtotal: weregild.money.Money<C>
    pub tax: weregild.money.Money<C>
    pub total: weregild.money.Money<C>
}
```

Legal transitions: `Draft -> Issued` (`issue`), `Issued -> Paid` (`pay`), `Draft | Issued -> Void`
(`void`). `add_line` is legal only while `Draft`. All transition functions return a new value.
`LineItem.net/tax/gross`, `Invoice.add_line/issue/pay/void` and `Invoice.totals` carry T1
`ensures` clauses (scale, result state, `subtotal + tax = total`).

### Line items

| Signature | Description |
|---|---|
| `pub fn LineItem.new<C>(description: str, quantity: decimal.Decimal, unit_price: weregild.money.Money<C>, vat_bps: u32) -> LineItem<C>` | Builds a line item, owning a copy of `description`. |
| `pub fn LineItem.net<C>(item: LineItem<C>) -> weregild.money.Money<C> fails { decimal.InvalidScale, std.Overflow }` | Line net: `unit_price * quantity`, rounded once HalfEven into the minor unit. |
| `pub fn LineItem.tax<C>(item: LineItem<C>) -> weregild.money.Money<C> fails { decimal.InvalidScale, std.Overflow }` | Line tax: `net * vat_bps / 10000`, rounded once HalfEven into the minor unit. |
| `pub fn LineItem.gross<C>(item: LineItem<C>) -> weregild.money.Money<C> fails { decimal.InvalidScale, std.Overflow }` | Line gross: net plus tax. |

### Invoice

| Signature | Description |
|---|---|
| `pub fn Invoice.new<C>(number: str, move cur: C) -> Invoice<C>` | New empty Draft invoice with the given number in currency `C`. |
| `pub fn Invoice.line_count<C>(inv: Invoice<C>) -> u64` | Number of lines on the invoice. |
| `pub fn Invoice.add_line<C>(inv: Invoice<C>, item: LineItem<C>) -> Invoice<C> fails { InvoiceError }` | Appends a line; only legal while Draft. Ensures the result is still Draft. |
| `pub fn Invoice.issue<C>(inv: Invoice<C>) -> Invoice<C> fails { InvoiceError }` | `Draft -> Issued`; requires at least one line and a non-empty number. |
| `pub fn Invoice.pay<C>(inv: Invoice<C>) -> Invoice<C> fails { InvoiceError }` | `Issued -> Paid`; Draft fails `NotIssued`, Paid fails `AlreadyPaid`. |
| `pub fn Invoice.void<C>(inv: Invoice<C>) -> Invoice<C> fails { InvoiceError }` | `Draft | Issued -> Void`; a Paid invoice cannot be voided. |
| `pub fn Invoice.totals<C>(inv: Invoice<C>) -> Totals<C> fails { decimal.InvalidScale, std.Overflow }` | Sums line nets, line taxes and the grand total penny-exactly on demand (never cached). |

### Idempotency and the invoice book

```blood
@derive(Eq)
pub struct IdempotencyKey { raw: str }   // raw is private

pub linear struct OneShotKey { inner: IdempotencyKey }   // linear, private field

@derive(Copy, Eq, Show)
pub enum InvoiceCommand { Issue, Pay, Void }

pub enum Outcome<C: weregild.currency.Currency + std.Copy> {
    Applied { invoice: Invoice<C>, key: IdempotencyKey }
    Replayed { invoice: Invoice<C>, key: IdempotencyKey }
}

pub struct InvoiceBook<C: weregild.currency.Currency + std.Copy> {
    seq: u64,                    // private
    current: Invoice<C>,         // private
    journal: Vec<...>,           // private
}
```

| Signature | Description |
|---|---|
| `pub fn IdempotencyKey.from(text: str) -> IdempotencyKey` | Builds a key from owned text. |
| `pub fn IdempotencyKey.value(key: IdempotencyKey) -> str` | The key's text as an owned string. |
| `pub fn IdempotencyKey.is_empty(key: IdempotencyKey) -> bool` | True when the key carries no text. |
| `pub fn IdempotencyKey.matches(a: IdempotencyKey, b: IdempotencyKey) -> bool` | Value equality of two keys. |
| `pub fn OneShotKey.from(text: str) -> OneShotKey` | Builds a linear single-use key owning a copy of `text`. |
| `pub fn OneShotKey.into_key(move key: OneShotKey) -> IdempotencyKey` | Consumes a one-shot key and returns its affine key. |
| `pub fn OneShotKey.value(move key: OneShotKey) -> str` | Key text; consumes the one-shot key. |
| `pub fn Outcome.invoice<C>(o: Outcome<C>) -> Invoice<C>` | The invoice carried by the outcome (owned copy). |
| `pub fn Outcome.key<C>(o: Outcome<C>) -> IdempotencyKey` | The idempotency key carried by the outcome. |
| `pub fn Outcome.is_applied<C>(o: Outcome<C>) -> bool` | True when the outcome is the fresh `Applied` case. |
| `pub fn Outcome.is_replayed<C>(o: Outcome<C>) -> bool` | True when the outcome is the recorded `Replayed` case. |
| `pub fn InvoiceBook.new<C>(move inv: Invoice<C>) -> InvoiceBook<C>` | Book whose current invoice is `inv`, empty key journal, counter at zero. |
| `pub fn InvoiceBook.current<C>(book: InvoiceBook<C>) -> Invoice<C>` | The book's current invoice (a copy). |
| `pub fn InvoiceBook.sequence<C>(book: InvoiceBook<C>) -> u64` | How many numbers the book has handed out. |
| `pub fn InvoiceBook.applied_count<C>(book: InvoiceBook<C>) -> u64` | How many distinct keys the book has applied. |
| `pub fn InvoiceBook.next_number<C>(mut book: InvoiceBook<C>, series_prefix: str) -> str fails { std.Overflow }` | Next sequential number `PREFIX-000001`, `PREFIX-000002`, ...; the counter advances by one per call and fails `std.Overflow` at `u64::MAX`. |
| `pub fn InvoiceBook.apply<C>(mut book: InvoiceBook<C>, key: IdempotencyKey, command: InvoiceCommand) -> Outcome<C> fails { InvoiceError }` | Applies a lifecycle command under `key`; a known key returns `Replayed` without changing state, journal or sequence; a refused command records nothing. |
| `pub fn InvoiceBook.apply_once<C>(mut book: InvoiceBook<C>, move key: OneShotKey, command: InvoiceCommand) -> Outcome<C> fails { InvoiceError }` | Linear-key variant of `apply`: consumes the one-shot key; same replay/failure semantics. |
- `InvoiceBook.rebind(book, move draft) -> InvoiceBook` — replaces `current` keeping `seq` and the key journal (WER-02/WER-19).

---

## weregild.credit

Credit notes and the credit ledger: a credit note reverses all or part of an issued
invoice using the same single-rounding line arithmetic as `weregild.invoice`, and the
ledger bounds cumulative credits per invoice at the invoice gross, numbers credit notes
sequentially and replays repeated idempotency keys (WER-29, WER-30).

```blood
@derive(Copy, Eq, Show)
pub enum CreditStatus { Draft, Issued, Void }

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

pub struct CreditNote<C: weregild.currency.Currency + std.Copy> {
    pub number: str
    pub invoice_number: str
    pub status: CreditStatus
    pub lines: Vec<weregild.invoice.LineItem<C>>
    pub cur: C
}

pub enum CreditOutcome<C: weregild.currency.Currency + std.Copy> {
    Applied { note: CreditNote<C>, key: weregild.invoice.IdempotencyKey }
    Replayed { note: CreditNote<C>, key: weregild.invoice.IdempotencyKey }
}

pub struct CreditLedger<C: weregild.currency.Currency + std.Copy> // opaque: counter, credited totals, journal
```

| Function | Contract |
|---|---|
| `pub fn CreditNote.new<C>(number: str, invoice_number: str, move cur: C) -> CreditNote<C>` | New empty Draft credit note against `invoice_number` in currency `C`. |
| `pub fn CreditNote.line_count<C>(note: CreditNote<C>) -> u64` | Number of credited lines. |
| `pub fn CreditNote.add_line<C>(note: CreditNote<C>, item: LineItem<C>) -> CreditNote<C> fails { CreditError }` | Appends a credited line; only legal while Draft (`ensures` result is Draft). |
| `pub fn CreditNote.issue<C>(note: CreditNote<C>) -> CreditNote<C> fails { CreditError }` | Draft -> Issued; needs one line, a non-empty number and a non-empty invoice reference. |
| `pub fn CreditNote.void<C>(note: CreditNote<C>) -> CreditNote<C> fails { CreditError }` | Draft or Issued -> Void; Void is terminal. |
| `pub fn CreditNote.totals<C>(note: CreditNote<C>) -> weregild.invoice.Totals<C> fails { decimal.InvalidScale, std.Overflow }` | Subtotals recomputed from the lines with the invoice line arithmetic (WER-01). |
| `pub fn CreditOutcome.note<C>(o: CreditOutcome<C>) -> CreditNote<C>` | The credited note carried by the outcome. |
| `pub fn CreditOutcome.key<C>(o: CreditOutcome<C>) -> weregild.invoice.IdempotencyKey` | The key carried by the outcome. |
| `pub fn CreditOutcome.is_applied<C>(o: CreditOutcome<C>) -> bool` | True for the fresh `Applied` case. |
| `pub fn CreditOutcome.is_replayed<C>(o: CreditOutcome<C>) -> bool` | True for the recorded `Replayed` case. |
| `pub fn CreditLedger.new<C>() -> CreditLedger<C>` | Empty ledger: counter zero, no credited invoice, no journal entry. |
| `pub fn CreditLedger.sequence<C>(ledger: CreditLedger<C>) -> u64` | How many credit numbers the ledger has handed out. |
| `pub fn CreditLedger.note_count<C>(ledger: CreditLedger<C>) -> u64` | How many distinct credit keys the ledger has applied. |
| `pub fn CreditLedger.credited_for<C>(ledger: CreditLedger<C>, invoice_number: str, move cur: C) -> weregild.money.Money<C>` | Gross already credited against `invoice_number`; zero when none. |
| `pub fn CreditLedger.next_number<C>(mut ledger: CreditLedger<C>, series_prefix: str) -> str fails { std.Overflow }` | Next sequential number `PREFIX-000001`, ...; fails `std.Overflow` at `u64::MAX`. |
| `pub fn CreditLedger.apply<C>(mut ledger: CreditLedger<C>, key: IdempotencyKey, invoice_gross: Money<C>, note: CreditNote<C>) -> CreditOutcome<C> fails { CreditError, decimal.InvalidScale, std.Overflow }` | Credits `invoice_gross` by a well-formed Issued note under `key`: replay for a recorded key, otherwise a positive total and a cumulative credit within the stored gross, else `OverCredit`; the gross cap is fixed by the first credit (`GrossMismatch` on a later different value); a refusal records nothing. |
| `pub fn CreditLine.new<C>(invoice_number: str, move gross: Money<C>, move credited: Money<C>) -> CreditLine<C>` | Builds a credited-invoice view: number, gross cap, cumulative credited. |
| `pub fn CreditJournalRecord.new<C>(key_text: str, move note: CreditNote<C>) -> CreditJournalRecord<C>` | Builds a journal record from key text and note. |
| `pub fn CreditJournalRecord.key_text<C>(rec: CreditJournalRecord<C>) -> str` | The recorded key text. |
| `pub fn CreditJournalRecord.note<C>(rec: CreditJournalRecord<C>) -> CreditNote<C>` | The recorded note. |
| `pub fn CreditLedger.credited_lines<C>(ledger: CreditLedger<C>) -> Vec<CreditLine<C>>` | Every credited invoice in first-credit order. |
| `pub fn CreditLedger.journal<C>(ledger: CreditLedger<C>) -> Vec<CreditJournalRecord<C>>` | Applied journal entries in application order. |
| `pub fn CreditLedger.from_parts<C>(seq: u64, credited: Vec<CreditLine<C>>, journal: Vec<CreditJournalRecord<C>>) -> CreditLedger<C> fails { std.Malformed }` | Rebuilds a ledger from persisted parts; distinct keys and invoice numbers, credited <= gross, counter below `u64::MAX`. |

---

## weregild.einvoice

UBL 2.1 / EN 16931 invoice XML export (WER-31): a deterministic document over the invoice
arithmetic with every text field XML-escaped.

```blood
pub struct Party {
    pub name: str
    pub vat_id: str
    pub country: str
}

@derive(Copy, Eq, Show)
pub enum EinvoiceError {
    EmptyInvoice
    MissingNumber
    MissingPartyName
    MissingPartyVat
    MissingPartyCountry
    BadIssueDate
    InvalidCharacter
}
```

| Function | Contract |
|---|---|
| `pub fn Party.new(name: str, vat_id: str, country: str) -> Party` | Builds a trade party with a VAT id and ISO alpha-2 country. |
| `pub fn escape_xml(text: str) -> str` | Escapes `&`, `<`, `>`, `"`, `'` to their predefined entities; other bytes pass through. |
| `pub fn valid_issue_date(text: str) -> bool` | True for a `YYYY-MM-DD` date: year 0001..9999, month 01..12, day valid for that month and year (leap years included). |
| `pub fn xml_text_ok(text: str) -> bool` | True when `text` contains no character XML 1.0 forbids (no C0 control except tab/LF/CR, no U+FFFE/U+FFFF). |
| `pub fn to_ubl<C>(inv: Invoice<C>, seller: Party, buyer: Party, issue_date: str) -> str fails { EinvoiceError, decimal.InvalidScale, std.Overflow }` | Renders the UBL 2.1 invoice: id, issue date, currency, supplier/customer parties, tax total with one `cac:TaxSubtotal` VAT breakdown row per rate in ascending rate order (`cbc:TaxableAmount`, `cbc:TaxAmount`, `cac:TaxCategory` id `S` and the percent), legal monetary totals and one `cac:InvoiceLine` per line, each carrying `<cbc:ID>S</cbc:ID>` in its `cac:ClassifiedTaxCategory`. Refuses an empty or voided invoice, an empty number, an incomplete party and a malformed date. |
| `pub fn to_ubl_credit_note<C>(note: weregild.credit.CreditNote<C>, seller: Party, buyer: Party, issue_date: str) -> str fails { EinvoiceError, decimal.InvalidScale, std.Overflow }` | Renders a UBL 2.1 `CreditNote`: id, issue date, currency, the referenced invoice in `cac:BillingReference`, the parties, the tax total with one `cac:TaxSubtotal` per VAT rate, legal monetary totals and one `cac:CreditNoteLine` per credited line (`cbc:CreditedQuantity`). Refuses an empty or voided note, an empty or non-XML-safe number or referenced invoice, an incomplete party and a malformed date. |
| `pub fn parse_ubl<C>(text: str, move cur: C) -> ImportedInvoice<C> fails { UblError, decimal.InvalidScale, std.Overflow }` | Reads a UBL 2.1 `Invoice` document (the shape `to_ubl` writes) back into an issued `weregild.invoice.Invoice<C>` plus the supplier, the customer and the issue date (`ImportedInvoice<C>`). The document currency must be `cur` and every `currencyID` attribute must name it; the id, the issue date, both parties, every `cac:InvoiceLine` (quantity, description, VAT category `S`, VAT rate, unit price) and the declared monetary totals are read and checked against the exact line arithmetic. Refuses with a declared `UblError`: a foreign root element, malformed markup, a DOCTYPE or CDATA section, an unknown entity or a character reference, an element outside the mapped subset, a foreign currency, a missing party or line field, a non-`S` tax category, a VAT percent not representable in hundredths, a bad quantity, amount or date, a document with no lines and any declared amount that disagrees with the arithmetic. |
| `pub fn parse_ubl_credit_note<C>(text: str, move cur: C) -> ImportedCreditNote<C> fails { UblError, decimal.InvalidScale, std.Overflow }` | Reads a UBL 2.1 `CreditNote` document (the shape `to_ubl_credit_note` writes) back into an issued `weregild.credit.CreditNote<C>` plus the supplier, the customer and the issue date (`ImportedCreditNote<C>`), including the referenced invoice id in `cac:BillingReference`; same checks and the same declared `UblError` refusals as `parse_ubl`. |

---

## weregild.typed_invoice

A compile-time type-state layer over `Invoice<C>`. Each lifecycle state is a zero-sized
marker; only the transitions legal from a state exist as methods, so an illegal transition
is a compile error (the runtime `InvoiceStatus` stays as the backstop). The package is part
of the pure `weregild` library.

```blood
@derive(Copy, Eq, Show)
pub struct DraftState {}
@derive(Copy, Eq, Show)
pub struct IssuedState {}
@derive(Copy, Eq, Show)
pub struct PaidState {}
@derive(Copy, Eq, Show)
pub struct VoidState {}

pub trait Voidable {
    fn can_void(s: Self) -> bool
}

pub struct TypedInvoice<C: weregild.currency.Currency + std.Copy, S> {
    inner: weregild.invoice.Invoice<C>    // private
    _s: S                                 // private
}
```

`Voidable` is implemented for `DraftState` and `IssuedState` only (`can_void` returns
`true`); `PaidState` and `VoidState` do not implement it, so `void` is unavailable on them.

| Signature | Description |
|---|---|
| `pub fn TypedInvoice.new<C>(number: str, move cur: C) -> TypedInvoice<C, DraftState>` | New empty Draft invoice tagged `DraftState`. |
| `pub fn TypedInvoice.add_line<C>(typed: TypedInvoice<C, DraftState>, item: weregild.invoice.LineItem<C>) -> TypedInvoice<C, DraftState> fails { weregild.invoice.InvoiceError }` | Appends a line; exists only for `DraftState`. |
| `pub fn TypedInvoice.issue<C>(typed: TypedInvoice<C, DraftState>) -> TypedInvoice<C, IssuedState> fails { weregild.invoice.InvoiceError }` | Draft -> Issued. |
| `pub fn TypedInvoice.pay<C>(typed: TypedInvoice<C, IssuedState>) -> TypedInvoice<C, PaidState> fails { weregild.invoice.InvoiceError }` | Issued -> Paid. |
| `pub fn TypedInvoice.void<C, S: Voidable>(typed: TypedInvoice<C, S>) -> TypedInvoice<C, VoidState> fails { weregild.invoice.InvoiceError }` | Draft or Issued -> Void. |
| `pub fn TypedInvoice.invoice<C, S>(typed: TypedInvoice<C, S>) -> weregild.invoice.Invoice<C>` | Copy of the wrapped invoice (runtime status backstop). |
| `pub fn TypedInvoice.number<C, S>(typed: TypedInvoice<C, S>) -> str` | Invoice number. |
| `pub fn TypedInvoice.runtime_status<C, S>(typed: TypedInvoice<C, S>) -> weregild.invoice.InvoiceStatus` | Runtime status stored in the wrapped invoice. |
| `pub fn TypedInvoice.line_count<C, S>(typed: TypedInvoice<C, S>) -> u64` | Number of lines. |
| `pub fn TypedInvoice.totals<C, S>(typed: TypedInvoice<C, S>) -> weregild.invoice.Totals<C> fails { decimal.InvalidScale, std.Overflow }` | Totals of the wrapped invoice, identical to `Invoice.totals`. |

---

## weregild.subscription

Plans, half-open billing cycles and subscription status.

```blood
@derive(Copy, Eq)
pub struct Cycle { pub start_day: i64, pub end_day: i64 }

pub struct Plan<C> {
    pub code: str
    pub period_amount: weregild.money.Money<C>
    pub period_days: i64
}

@derive(Copy, Eq)
pub enum SubscriptionStatus { Trialing, Active, Canceled }

pub struct Subscription<C> {
    pub plan: Plan<C>
    pub cycle: Cycle
    pub status: SubscriptionStatus
}
```

Day numbers count days since the epoch; cycles are half-open `[start_day, end_day)`.

| Signature | Description |
|---|---|
| `pub fn Cycle.new(start_day: i64, end_day: i64) -> Cycle fails { std.Malformed }` | Builds a cycle, refusing a range that ends before it starts or whose length would overflow `i64`. |
| `pub fn Cycle.days(c: Cycle) -> i64` | Length of the cycle in whole days (saturating for direct extreme literals). |
| `pub fn Cycle.overlap(a: Cycle, b: Cycle) -> i64` | Days shared by two cycles; zero when disjoint. |
| `pub fn Cycle.contains(c: Cycle, day: i64) -> bool` | Membership of a day in `[start_day, end_day)`. |
| `pub fn Plan.new<C>(code: str, period_amount: weregild.money.Money<C>, period_days: i64) -> Plan<C> fails { std.Malformed }` | Builds a plan, refusing a non-positive `period_days`. |
| `pub fn Subscription.new<C>(plan: Plan<C>, cycle: Cycle) -> Subscription<C>` | New active subscription for `plan` over `cycle`. |
| `pub fn Subscription.trial<C>(plan: Plan<C>, cycle: Cycle) -> Subscription<C>` | New trial subscription; not billed until activated. |
| `pub fn activate<C>(sub: Subscription<C>) -> Subscription<C>` | Promotes a subscription to active. |
| `pub fn cancel<C>(sub: Subscription<C>) -> Subscription<C>` | Marks a subscription as canceled. |

---

## weregild.proration

Exact day-based proration, mid-cycle plan changes and cancellation credits.

```blood
@derive(Copy)
pub struct Proration<C> {
    pub credit: weregild.money.Money<C>
    pub charge: weregild.money.Money<C>
    pub net: weregild.money.Money<C>
}
```

`prorate` carries a T1 `ensures` for the scale, the `0 <= prorate <= amount` bounds, the
`kept == total` identity and the declared-failure conditions.

| Signature | Description |
|---|---|
| `pub fn prorate<C>(amount: weregild.money.Money<C>, kept_days: i64, total_days: i64, rounding: decimal.Rounding) -> weregild.money.Money<C> fails { std.Malformed, std.DivByZero, decimal.InvalidScale, std.Overflow }` | `(amount * kept_days) / total_days` with a single rounding into the minor unit; negative days fail `std.Malformed`, `total_days == 0` fails `std.DivByZero`. |
| `pub fn change_plan<C>(current: weregild.subscription.Subscription<C>, next: weregild.subscription.Plan<C>, at_day: i64, rounding: decimal.Rounding) -> Proration<C> fails { std.Malformed, std.DivByZero, decimal.InvalidScale, std.Overflow }` | Credits unused days of `current`'s plan and charges the remaining days of `next` over the same cycle (`net = charge - credit`). |
| `pub fn cancel_at<C>(sub: weregild.subscription.Subscription<C>, at_day: i64, rounding: decimal.Rounding) -> Proration<C> fails { std.Malformed, std.DivByZero, decimal.InvalidScale, std.Overflow }` | Cancels at `at_day`: credits unused days, charges nothing, `net = -credit`; credits zero at cycle end. |

Both windows are clamped to the subscription cycle: before the cycle start they prorate the
full cycle; at or after the cycle end they credit zero.

---

## weregild.usage

Idempotent usage event ingestion, windowed sums and tiered rating.

```blood
@derive(Copy, Eq)
pub enum UsageError { EmptyId, EmptyMetric, NonPositiveQuantity }

@derive(Copy, Eq)
pub enum Ingest { Accepted, Duplicate, Conflict }

@derive(Copy, Eq)
pub enum TierMode { Graduated, Volume }

pub struct UsageEvent {
    pub id: str
    pub metric: str
    pub quantity: decimal.Decimal
    pub at: u64
}

pub struct UsageLedger { events: Vec<UsageEvent> }   // events is private

@derive(Copy)
pub struct Tier<C> {
    pub up_to: Option<decimal.Decimal>
    pub unit_price: weregild.money.Money<C>
}

pub struct PricePlan<C> {
    pub metric: str
    pub tiers: Vec<Tier<C>>
    pub mode: TierMode
}

pub struct Rated<C> {
    pub metric: str
    pub quantity: decimal.Decimal
    pub lines: Vec<weregild.money.Money<C>>
    pub total: weregild.money.Money<C>
}
```

`UsageLedger.total` / `total_between` ensure a non-negative sum; `rate` ensures zero
quantity yields no lines and a positive volume quantity yields at least one line.

| Signature | Description |
|---|---|
| `pub fn UsageEvent.new(id: str, metric: str, quantity: decimal.Decimal, at: u64) -> UsageEvent fails { UsageError }` | Builds a usage event and refuses malformed payloads. |
| `pub fn UsageEvent.validate(event: UsageEvent) -> () fails { UsageError }` | Validates an event: id and metric non-empty, quantity strictly positive. |
| `pub fn UsageLedger.new() -> UsageLedger` | Empty ledger. |
| `pub fn UsageLedger.len(ledger: UsageLedger) -> u64` | Number of distinct events stored. |
| `pub fn UsageLedger.ids(ledger: UsageLedger) -> Vec<str>` | Event ids in insertion order. |
| `pub fn UsageLedger.ingest(mut ledger: UsageLedger, event: UsageEvent) -> Ingest fails { UsageError }` | Fresh id -> `Accepted`; repeated id with the same payload -> `Duplicate`; same id with a different payload -> `Conflict`; malformed events fail and are never stored. |
| `pub fn UsageLedger.total(ledger: UsageLedger, metric: str) -> decimal.Decimal fails { std.Overflow }` | Sum of every quantity for `metric` across the whole ledger (zero when none). |
| `pub fn UsageLedger.total_between(ledger: UsageLedger, metric: str, from: u64, to: u64) -> decimal.Decimal fails { std.Overflow }` | Sum of quantities for `metric` with `from <= at < to`. |
| `pub fn rate<C>(plan: PricePlan<C>, quantity: decimal.Decimal, rounding: decimal.Rounding) -> Vec<weregild.money.Money<C>> fails { std.Malformed, decimal.InvalidScale, std.Overflow }` | Rates `quantity` against `plan`: one line per tier slice (empty vector for non-positive quantity), each `unit_price * slice` rounded once; an empty tier table fails `std.Malformed`. |
| `pub fn charge<C>(plan: PricePlan<C>, ledger: UsageLedger, at_period_end: u64, rounding: decimal.Rounding) -> Vec<weregild.money.Money<C>> fails { std.Malformed, std.Overflow, decimal.InvalidScale }` | Charges all usage of `plan.metric` strictly before `at_period_end` (`[0, at_period_end)`). |
| `pub fn charge_total<C>(plan: PricePlan<C>, ledger: UsageLedger, at_period_end: u64, rounding: decimal.Rounding) -> weregild.money.Money<C> fails { std.Malformed, std.Overflow, decimal.InvalidScale }` | Sum of the `charge` lines; zero in the plan's currency when nothing is billable. |
| `pub fn UsageLedger.rollup<C>(ledger: UsageLedger, plan: PricePlan<C>, from: u64, to: u64, rounding: decimal.Rounding) -> Rated<C> fails { std.Malformed, std.Overflow, decimal.InvalidScale }` | Aggregates `plan.metric` over `[from, to)` and rates it against `plan`. |

`Graduated` prices each tier's slice at its own unit price (plans are expected to end with an
unbounded tier; a quantity beyond a finite last tier is left unrated). `Volume` prices the
whole quantity at the unit price of the first tier whose `up_to >= quantity` (or the unbounded
tier; beyond every finite tier it uses the last tier). A plan must have at least one tier;
`rate`, `charge`, `charge_total` and `rollup` fail `std.Malformed` on an empty tier list.

---

## weregild.fx

Compile-time ECB-style reference rates against EUR and single-rounding conversions.

```blood
pub const REFERENCE_DATE: str = "2026-12-24"

pub struct FxRate {
    pub code: str
    pub per_eur: decimal.Decimal
}

pub struct FxTable { date: str, rates: Vec<FxRate> }   // both fields are private
```

The bundled table covers 14 codes (`EUR USD GBP CHF JPY SEK NOK DKK PLN CZK HUF RON BGN KWD`)
as exact decimal literals parsed at lookup time. A caller-supplied table (`FxTable.custom`)
replaces that snapshot: it carries up to `MAX_CUSTOM_RATES` (64) rates of its own, so a
currency outside the bundled fourteen (AUD, for example) or a real dated rate series can be
converted by every function that takes an `FxTable`.

`FxRate.eur_per_unit`, `to_target` and `eur_to` carry T1 `ensures` clauses: reciprocal
non-negativity for a non-negative rate, the target scale, and the EUR-target identity case.

| Signature | Description |
|---|---|
| `pub fn FxTable.reference() -> FxTable` | The bundled ECB-style table labelled `REFERENCE_DATE`. |
| `pub fn FxTable.from_date(date: str) -> FxTable` | A table labelled with a caller-supplied date (same bundled rates). |
| `pub fn FxTable.date(table: FxTable) -> str` | Date label of this rate table. |
| `pub fn FxTable.custom(date: str, move rates: Vec<FxRate>) -> FxTable fails { std.Malformed }` | A caller-supplied rate table dated `date`: its own rates replace the bundled snapshot. Every code must be three ASCII capital letters, every `per_eur` positive and the codes distinct, with 1..=64 rows; an empty table, a bad code, a non-positive rate or a duplicate code fails `std.Malformed`. |
| `pub fn FxTable.is_custom(table: FxTable) -> bool` | True when the table carries a caller-supplied rate set rather than the bundled snapshot. |
| `pub fn FxTable.as_of(tables: [FxTable], date: str) -> Option<FxTable>` | The table whose `FxTable.date` is the latest one not after `date` (`YYYY-MM-DD` strings compare bytewise), or `None` when the list is empty or every table is later; on a tie the last table in the list wins. |
| `pub fn FxTable.lookup(table: FxTable, code: str) -> Option<FxRate>` | Looks up a currency by ISO 4217 code (case-sensitive) in the table's own rates — the caller's when it is custom, the bundled snapshot otherwise; unknown codes return `None`. |
| `pub fn FxRate.eur_per_unit(rate: FxRate) -> decimal.Decimal fails { std.DivByZero, std.Overflow }` | Reciprocal rate: how many euro one unit of this currency buys. |
| `pub fn to_target<C1, C2>(amount: weregild.money.Money<C1>, table: FxTable, move target: C2, rounding: decimal.Rounding) -> weregild.money.Money<C2> fails { decimal.InvalidScale, std.DivByZero, std.Overflow, std.Malformed }` | Converts through the EUR cross rate, rounding exactly once into the target's minor units; unknown source or target fails `std.Malformed`. |
| `pub fn to_eur<C1>(amount: weregild.money.Money<C1>, table: FxTable, rounding: decimal.Rounding) -> weregild.money.Money<weregild.currency.EUR> fails { decimal.InvalidScale, std.DivByZero, std.Overflow, std.Malformed }` | Converts any table currency into euro. |
| `pub fn eur_to<C>(eur: weregild.money.Money<weregild.currency.EUR>, table: FxTable, move target: C, rounding: decimal.Rounding) -> weregild.money.Money<C> fails { decimal.InvalidScale, std.DivByZero, std.Overflow, std.Malformed }` | Converts a euro amount into target currency `C`. |

---

## weregild.format

glotte-backed locale formatting for money amounts.

| Signature | Description |
|---|---|
| `pub fn format_money<C>(m: weregild.money.Money<C>, locale_tag: str) -> str` | Formats `m` in the currency style of `locale_tag` (locale grouping, decimal separator, code placement, exact minor-unit fraction digits); an unparseable locale tag falls back to `format_money_fallback`. |
| `pub fn format_money_fallback<C>(m: weregild.money.Money<C>) -> str` | Locale-free canonical format (`"EUR 12.34"`, delegates to `Money.format`). |
| `pub fn parse_money<C>(text: str, locale_tag: str, move cur: C) -> weregild.money.Money<C> fails { std.Malformed, decimal.InvalidScale, decimal.Inexact, std.Overflow }` | Parses an amount written in `locale_tag`'s convention: the locale's decimal separator (probed from glotte) splits units from fraction digits, the digits of the Arabic-Indic, Extended Arabic-Indic, Devanagari and fullwidth numbering systems and the Arabic decimal separator normalise to ASCII, one leading or trailing ISO code or currency symbol is stripped, grouping separators are accepted in well-formed Latin (first 1..3 digits, later groups exactly 3) or Indian (3-2-2) groups, then the normalised decimal is handed to `Money.parse`. |

Both formatters are infallible. Unknown or malformed tags never fail; they fall back to the
canonical format. Locale data (glotte) ships numeric data for its 15 bundled locales (listed
in [FORMATS.md](FORMATS.md)).

`parse_money` is fallible by design: an empty, sign-only or non-numeric amount, a second
decimal separator, a malformed group (a first group over three digits or a later group not
exactly three in Latin grouping; a wrong group in an Indian-grouping locale), a currency
code or symbol other than the currency's own and an unparseable locale tag all fail
`std.Malformed`; non-zero digits beyond the currency's minor unit fail `decimal.Inexact`
rather than rounding (trailing zeros rescale exactly), and one separator kind per amount is
enforced (`1,234'567.89` is refused). The digits of the Arabic-Indic, Extended
Arabic-Indic, Devanagari and fullwidth numbering systems and the Arabic decimal separator
normalise to ASCII, and a single leading or trailing ISO code or currency symbol (with
optional spaces, no-break spaces and bidi marks) is stripped before the numeric parse.
Values beyond `i64` minor units still parse exactly; `Money.minor` reports the overflow.

---

## weregild.aging

Accounts-receivable ageing, declared in `weregild/aging.blood` with namespace `weregild`,
so the names are `weregild.AgingItem`, `weregild.days_past_due`, `weregild.add_days`,
`weregild.due_date` and `weregild.aging` (`WER-40`).

| Signature | Description |
|---|---|
| `pub struct AgingItem` | `pub invoice_number: str`, `pub due_date: str`, `pub gross_minor: i64`, `pub paid_minor: i64` — a snapshot of one issued invoice's due date and exact minor-unit amounts; the caller supplies the due date. |
| `pub struct AgingBucket` | `pub label: str`, `pub count: u64`, `pub outstanding_minor: i64` — one ageing bucket. |
| `pub struct AgingReport` | `pub as_of: str`, `pub buckets: Vec<AgingBucket>`, `pub total_minor: i64` — the report as of one date, with the five buckets in fixed order and the sum of their outstanding totals. |
| `pub fn days_past_due(due_date: str, as_of: str) -> i64 fails { std.Malformed }` | Whole proleptic-Gregorian calendar days from `due_date` to `as_of`; both dates must be real ISO `YYYY-MM-DD` dates (year 1..9999, 29 February only in a leap year), else `std.Malformed`. A due date after `as_of` yields a negative count (`WER-40`). |
| `pub fn add_days(date: str, days: i64) -> str fails { std.Malformed }` | Shifts the real ISO date `date` by the signed day offset `days` on the proleptic Gregorian calendar. The offset is exclusive: `add_days(d, 0)` is `d`, a positive offset returns the date that many days later (`2026-01-31` + 1 = `2026-02-01`) and a negative offset that many days earlier (`2026-01-01` - 1 = `2025-12-31`). A malformed date or a result outside year 1..9999 fails `std.Malformed` (`WER-40`). |
| `pub fn due_date(issue_date: str, terms_days: u64) -> str fails { std.Malformed }` | The due date under net terms of `terms_days` days: `add_days(issue_date, terms_days as i64)`, so 0 terms returns the issue date itself. A malformed `issue_date` or a due date outside year 1..9999 fails `std.Malformed` (`WER-40`). |
| `pub fn aging(items: Vec<AgingItem>, as_of: str) -> AgingReport fails { std.Malformed }` | Ages each item's outstanding (`gross_minor - paid_minor`) into the fixed buckets `current` (days <= 0, including a due date after `as_of`), `1-30` (1..30), `31-60` (31..60), `61-90` (61..90) and `90+` (91 or more days past due). A negative gross or paid amount, `paid_minor > gross_minor` (negative outstanding), a duplicate `invoice_number` and a malformed due date or `as_of` fail `std.Malformed`; a fully paid invoice adds one to its bucket's count with zero outstanding; the bucket outstanding totals sum exactly to `total_minor` (`WER-40`). |

No interest, penalties or dunning state are derived: ageing is a pure snapshot over the
caller's due dates (supplied directly, or derived from net terms with `due_date`) and amounts. Duplicate `invoice_number` values are refused `std.Malformed` — one invoice ages once —
and bucket accumulation uses checked integer
arithmetic, so outstanding totals that sum past `i64::MAX` fail rather than wrap.

---

## weregild.reconcile

Bank-statement ingest and reconciliation, declared in `weregild/reconcile.blood` with
namespace `weregild`, so the names are `weregild.Payment`, `weregild.parse_payments` and
`weregild.reconcile` (`WER-33`).

| Signature | Description |
|---|---|
| `pub struct Payment<C>` | `pub date: str`, `pub amount: weregild.money.Money<C>`, `pub reference: str` — one incoming payment. |
| `pub struct ReconLine` | `pub index: u64`, `pub date: str`, `pub reference: str`, `pub amount_minor: i64`, `pub invoice_number: str`, `pub matched: bool` — the outcome for one payment. |
| `pub fn Payment.new<C>(date: str, amount: weregild.money.Money<C>, reference: str) -> Payment<C>` | Builds a payment, owning copies of the strings. |
| `pub fn parse_payments<C>(text: str, locale_tag: str, move cur: C) -> Vec<Payment<C>> fails { std.Malformed, decimal.InvalidScale, decimal.Inexact, std.Overflow }` | Reads three-column `date,amount,reference` rows (LF or CRLF, blank rows skipped, fields trimmed). The separator is sniffed from the first non-blank row — comma, semicolon or tab, whichever splits it into exactly three fields — so a semicolon export with comma decimals (`2026-01-05;1 234,56;INV-1` under `fr-FR`) reads like a comma one. A field may be double-quoted with `""` for a literal quote (`"INV-1, part 2"`); a quote inside an unquoted field, an unterminated quote or junk after a closing quote fails the row. The first non-blank row may be a header naming `date`, `amount` and `reference` in any order (case-insensitive), which maps the columns. The amount is parsed with `parse_money` under `locale_tag` and must be positive; the date must be a real Gregorian `YYYY-MM-DD` calendar date (year 1..9999, 29 February only in a leap year). |
| `pub fn parse_aging_items<C>(text: str, locale_tag: str, move cur: C) -> Vec<weregild.AgingItem> fails { std.Malformed, decimal.InvalidScale, decimal.Inexact, std.Overflow }` | Reads an ageing extract as four-column `invoice,due_date,gross,paid` rows (LF or CRLF, blank rows skipped, fields trimmed). Same dialect rules as `parse_payments`: the separator is sniffed from the first non-blank row — comma, semicolon or tab, whichever splits it into four fields — a field may be RFC 4180 double-quoted, and a leading header naming `invoice`, `due_date`, `gross` and `paid` in any order (case-insensitive) maps the columns. Amounts are parsed with `parse_money` under `locale_tag`; a blank invoice number, a malformed due date, a negative or unparseable amount, `paid` above `gross`, a stray or unterminated quote and a wrong field count fail the declared error. |
| `pub fn reconcile<C>(payments: Vec<Payment<C>>, invoices: Vec<weregild.invoice.Invoice<C>>) -> Vec<ReconLine> fails { decimal.InvalidScale, std.Overflow }` | Settles payments in order: first an unmatched `Issued` invoice whose number equals the reference and whose gross equals the amount; otherwise the single remaining unmatched `Issued` invoice with that gross. Ambiguous or unknown payments stay unmatched; `Draft`, `Paid` and `Void` invoices are never matched and each invoice settles at most once. Returns one line per payment, in input order. |
| `pub struct Settlement` | `pub number: str`, `pub gross_minor: i64`, `pub paid_minor: i64`, `pub outstanding_minor: i64` — how far one `Issued` invoice is settled. |
| `pub struct Reconciliation` | `pub settlements: Vec<Settlement>`, `pub unapplied_minor: i64` — one settlement per `Issued` invoice in input order plus the payment money that found no balance. |
| `pub struct RefundRecord` | `pub invoice_number: str`, `pub amount_minor: i64`, `pub reason: str`, `pub date: str` — one recorded refund: the invoice whose paid amount was lowered, the refunded minor units, the trimmed reason and the ISO `YYYY-MM-DD` date. |
| `pub struct RefundJournal` | `pub reconciliation: Reconciliation`, `pub refunds: Vec<RefundRecord>` — a settlement journal together with its refund records in application order. |
| `pub fn settle<C>(payments: Vec<Payment<C>>, invoices: Vec<weregild.invoice.Invoice<C>>) -> Reconciliation fails { std.Malformed, decimal.InvalidScale, std.Overflow }` | Applies payments in order with partial payments and one payment settling several invoices: each payment goes first to the first `Issued` invoice its reference names, up to that invoice's outstanding balance, then any remainder cascades across the remaining `Issued` invoices in input order; a balance never goes negative, non-`Issued` invoices and `Issued` invoices with a non-positive gross are never settled (and their totals are never read), a non-positive payment fails `std.Malformed`, and leftover money is reported as `unapplied_minor` (`WER-34`). |
| `pub struct FeeSchedule` | `pub bps: u32`, `pub floor_minor: i64` — a processor fee schedule: basis points of each payment plus a flat minimum fee in the currency's minor units; a rate above 10000 bps or a negative floor is refused by `settle_scheduled`. |
| `pub fn settle_with_fee<C>(payments: Vec<Payment<C>>, invoices: Vec<weregild.invoice.Invoice<C>>, fee_bps: u32, rounding: decimal.Rounding, move cur: C) -> Reconciliation fails { std.Malformed, decimal.InvalidScale, std.Overflow, std.DivByZero }` | Settles when each payment carries a processor fee: `fee_bps` basis points of the payment are rounded once into the currency's minor unit with `rounding` and only the net is applied with the `settle` rules; a rate above 10000 basis points and a payment whose net is zero or negative fail `std.Malformed`, and `fee_bps == 0` settles exactly like `settle` (`WER-38`). |
| `pub fn settle_scheduled<C>(payments: Vec<Payment<C>>, invoices: Vec<weregild.invoice.Invoice<C>>, schedule: FeeSchedule, rounding: decimal.Rounding, move cur: C) -> Reconciliation fails { std.Malformed, decimal.InvalidScale, std.Overflow, std.DivByZero }` | Settles when each payment carries a scheduled processor fee: the fee is the larger of `schedule.bps` basis points of the payment (rounded once into the currency's minor unit with `rounding`) and `schedule.floor_minor`, and only the net is applied with the `settle` rules; a rate above 10000 basis points, a negative floor and a payment whose net is zero or below fail `std.Malformed`, and `bps == 0` with `floor_minor == 0` settles exactly like `settle` (`WER-38`). |
| `pub struct FeeRecord` | `pub invoice_number: str`, `pub fee_minor: i64` — one processor fee attributed to a settlement: the invoice whose applied payment(s) carried it and the fee in minor units. |
| `pub struct SettledJournal` | `pub reconciliation: Reconciliation`, `pub fees: Vec<FeeRecord>` — a settlement journal together with the fee recorded per settlement, in settlement order. |
| `pub fn settle_fees<C>(payments: Vec<Payment<C>>, invoices: Vec<weregild.invoice.Invoice<C>>, schedule: FeeSchedule, rounding: decimal.Rounding, move cur: C) -> SettledJournal fails { std.Malformed, decimal.InvalidScale, std.Overflow, std.DivByZero }` | Settles with the `settle_scheduled` fee schedule and records the fee per settlement: the fee `F` of a payment that reaches at least one settlement is split across the settlements it was applied to, in application order, as `share_i = floor(F * a_i / A)` on the applied net amounts `a_i` (`A` their sum), the leftover `F - sum(share_i)` handed out one minor unit each to the first settlements in application order; so the recorded fees sum to the total fee of the applied payments. An unapplied payment records nothing, a partially applied payment records its whole fee across the settlements it touched, and a settlement with no attributed fee has no record. A schedule rate above 10000 bps, a negative floor and a payment whose net is zero or below fail `std.Malformed`; a zero schedule settles exactly like `settle` and records no fee (`WER-38`). |
| `pub fn settle_converted<C, P>(payments: Vec<Payment<P>>, invoices: Vec<weregild.invoice.Invoice<C>>, table: weregild.fx.FxTable, rounding: decimal.Rounding, move cur: C) -> Reconciliation fails { std.Malformed, decimal.InvalidScale, std.Overflow, std.DivByZero }` | Cross-currency settlement: each payment in `P` is converted through the EUR cross of `table` with a single rounding into `C`'s minor unit (`WER-14`), then applied with the `settle` rules. Both currency codes must be carried by `table` (for a table currency, paying in the invoice currency is the WER-14 identity); a payment that converts to zero or below, an unknown source or target currency code and a refused rounding all fail their declared error (`WER-37`). |
| `pub fn settle_converted_dated<C, P>(payments: Vec<Payment<P>>, invoices: Vec<weregild.invoice.Invoice<C>>, tables: Vec<weregild.fx.FxTable>, rounding: decimal.Rounding, move cur: C) -> Reconciliation fails { std.Malformed, decimal.InvalidScale, std.Overflow, std.DivByZero }` | Per-payment dated cross-currency settlement: for each payment in `P` the table in `tables` whose `FxTable.date` equals that payment's own date is used to convert through the EUR cross with the single rounding of `settle_converted`, then the converted payments follow the `settle` rules. A payment date with no matching table, two tables carrying the same date, an empty table list, an unknown source or target currency code and a converted amount of zero or below all fail `std.Malformed` (`WER-37`). |
| `pub fn settle_converted_as_of<C, P>(payments: Vec<Payment<P>>, invoices: Vec<weregild.invoice.Invoice<C>>, tables: Vec<weregild.fx.FxTable>, rounding: decimal.Rounding, move cur: C) -> Reconciliation fails { std.Malformed, decimal.InvalidScale, std.Overflow, std.DivByZero }` | Like `settle_converted_dated`, but each payment is converted through the newest table dated on or before that payment's date (`FxTable.as_of`); a payment older than every table or an empty table list fails `std.Malformed`. |
| `pub fn refund<C>(prior: Reconciliation, invoice_number: str, amount: weregild.money.Money<C>) -> Reconciliation fails { std.Malformed, std.Overflow }` | Refunds part or all of a settled invoice: the named settlement's paid amount drops by `amount` and its outstanding balance rises by the same amount, every other settlement and the unapplied total are carried unchanged; the whole prior journal is validated like `resume` validates it (non-empty unique numbers, gross >= 0, paid inside `0..=gross`, outstanding = gross - paid); an unknown invoice number, a zero or negative refund and a refund larger than what was paid fail `std.Malformed` (`WER-36`). |
| `pub fn refund_recorded<C>(prior: RefundJournal, invoice_number: str, amount: weregild.money.Money<C>, reason: str, date: str) -> RefundJournal fails { std.Malformed, std.Overflow }` | Refunds part or all of a settled invoice and records why and when: `refund` is applied to `prior.reconciliation` and a `RefundRecord` carrying the trimmed `reason` and `date` is appended. `reason` must be non-empty once trimmed, at most 200 bytes and free of control bytes, `date` must be a real ISO `YYYY-MM-DD` calendar date, and every existing refund record is re-validated (non-empty invoice number, positive amount, valid reason and date); a bad reason or date, an over-refund, an unknown invoice or a non-positive amount fails `std.Malformed` (`WER-36`). |
| `pub fn resume<C>(prior: Reconciliation, payments: Vec<Payment<C>>, invoices: Vec<weregild.invoice.Invoice<C>>) -> Reconciliation fails { std.Malformed, decimal.InvalidScale, std.Overflow }` | Continues a previous reconciliation: each prior settlement seeds that invoice's already-paid amount, then the new payments are applied with the `settle` rules. A prior settlement naming an absent or non-`Issued` invoice, whose gross differs from the invoice gross, whose paid amount is negative or above the gross, and a prior that names the same invoice twice all fail `std.Malformed`; `unapplied_minor` restarts at zero because the prior run's unapplied money was already reported (`WER-35`). |

Because fields are never quoted, a comma-decimal locale's amount cannot carry a comma in
this format (the extra comma is refused as a malformed row); write plain decimal cents or
use a dot-decimal locale tag. `reconcile` is all-or-nothing per payment; `settle` is the
partial-payment path and `resume` carries a previous settlement forward. A reconciliation
journal (and its refund records, through `weregild.store.save_refund_journal` /
`load_refund_journal`) persists through `weregild.store.save_reconciliation` / `load_reconciliation`
(`@recon` section); the converted settlements, payment fees and refund records above
(`settle_converted`, `settle_converted_dated`, `settle_with_fee`, `settle_scheduled`,
`settle_fees`, `refund_recorded`) and their `@settled`/`@refunds` journals are covered by the
functions in this section. Budget envelopes, lock dates and SQL over postings are out of
scope.

---

## weregild.audit

Hash-chained append-only audit trail over `pkg/merkle` SHA-256. Declared in file
`weregild/audit.blood` with namespace `weregild`, so the names are `weregild.AuditLog`, etc.
`AuditLog.append` carries an `ensures` that `len == r.seq + 1`.

```blood
@derive(Copy, Show)
pub struct AuditEntry {
    pub seq: u64
    pub prev: merkle.Digest
    pub hash: merkle.Digest
    pub payload_hash: merkle.Digest
}

pub struct AuditLog {
    priv entries: Vec<AuditEntry>
    priv payloads: Vec<str>
}
```

Each entry hash commits to its sequence number, the previous entry's hash (the all-zero digest
at genesis) and `hash_leaf(payload)`, through `merkle.HashAlg.Sha256.hash_leaf` /
`hash_node`.

| Signature | Description |
|---|---|
| `pub fn AuditLog.new() -> AuditLog` | Empty audit log; `verify` is true and there is no head, entry or root. |
| `pub fn AuditLog.append(mut log: AuditLog, payload: str) -> AuditEntry` | Appends `payload` and returns the new chain entry. |
| `pub fn AuditLog.len(log: AuditLog) -> u64` | Number of entries in the log. |
| `pub fn AuditLog.entry(log: AuditLog, i: u64) -> Option<AuditEntry>` | Entry at index `i`, or none when out of range. |
| `pub fn AuditLog.payload(log: AuditLog, i: u64) -> Option<str>` | Payload text recorded at index `i`, or none when out of range. |
| `pub fn AuditLog.entries(log: AuditLog) -> Vec<AuditEntry>` | Owned copy of every chain entry, in order. |
| `pub fn AuditLog.payloads(log: AuditLog) -> Vec<str>` | Owned copy of every recorded payload, in order. |
| `pub fn AuditLog.head(log: AuditLog) -> Option<merkle.Digest>` | Hash of the most recent entry, or none for an empty log. |
| `pub fn verify_chain(entries: [AuditEntry], payloads: [str]) -> bool` | Recomputes the entire chain from genesis, checking sequence numbers, link hashes and payload hashes. |
| `pub fn AuditLog.verify(log: AuditLog) -> bool` | Verifies the whole chain in `log`. |
| `pub fn AuditLog.root(log: AuditLog) -> Option<merkle.Digest>` | Merkle tree root over the entry hashes, or none for an empty log. |
| `pub fn AuditLog.tree_head(log: AuditLog) -> Option<merkle.TreeHead>` | Canonical `<algorithm, tree_size, root>` head over the entry hashes, or none when empty. |
| `pub fn AuditLog.proof(log: AuditLog, i: u64) -> Option<merkle.Proof>` | Inclusion proof for entry `i`, or none when `i` is out of range or `pkg/merkle` cannot produce the proof. |
| `pub fn AuditLog.verify_inclusion(log: AuditLog, i: u64, proof: merkle.Proof, head: merkle.TreeHead) -> bool` | Verifies that `proof` binds entry `i`'s hash to the committed `head`; any merkle error becomes `false`. |
| `pub fn AuditLog.digest_hex(log: AuditLog) -> str` | Deterministic 64-character lowercase hex digest of the log (the Merkle root; the empty-tree root when empty). |

---

## weregild.anchor

External anchor over an `AuditLog`'s Merkle tree head (WER-28, tests also cite WER-05).
Declared in `weregild/anchor.blood` with namespace `weregild`, so the names are
`weregild.Anchor`, `weregild.anchor_from_log`, etc. See [SECURITY.md](SECURITY.md) for the
keyed-digest assumption and key handling, and [LIMITS.md](LIMITS.md) §6 for what it does not
cover.

```blood
pub struct Anchor {
    pub head: merkle.Digest    // Merkle root over the entry hashes
    pub size: u64              // entry count
    pub mac: merkle.Digest     // domain-separated keyed digest over head and size
}
```

The mac is a domain-separated keyed SHA-256 digest over
`"weregild-anchor-v1" || key bytes || head bytes || size (u64 LE)` computed through
`pkg/merkle`'s `HashAlg.Sha256.hash_leaf`. It is **not HMAC** (`charnel` signing keys are
unpublished); security rests on SHA-256 collision resistance and on caller key secrecy.
An anchor stored outside the log detects rollback to an older prefix, extension and a
same-length rewrite that leaves the log internally self-consistent.

| Signature | Description |
|---|---|
| `pub fn anchor_from_log(log: weregild.AuditLog, key: [u8]) -> Anchor fails { std.Malformed }` | Builds an anchor for `log` under `key`. The empty log anchors to `head = Digest.zero()`, `size = 0`. Fails `std.Malformed` when `key` is empty or `log.verify()` is false. |
| `pub fn Anchor.verify(anchor: Anchor, log: weregild.AuditLog, key: [u8]) -> bool` | True only when `anchor` agrees with the head, size and keyed mac recomputed from `log` under `key`. False for an empty key, an invalid log, a rewritten log or a rolled-back log. |
| `pub fn Anchor.matches(a: Anchor, b: Anchor) -> bool` | True when two anchors agree on `head`, `size` and `mac`. |
| `pub fn Anchor.inspect(anchor: Anchor) -> (str, u64)` | `(head_hex, size)`: lowercase 64-character hex of the anchored Merkle root and the anchored entry count. |

Severity of a failed `verify` is the caller's policy: `verify` returns `false`, it does not
fail. A caller that later loads a log from store plus an anchor from `store.load_anchor` must
call `Anchor.verify(anchor, log, key)`; a valid-hex tampered mac still loads from the file and
only `verify` catches it (the store rejects non-hex or structurally malformed anchor files as
`std.Malformed`).

---

## weregild.wire

Canonical compact JSON codecs for money, line items, totals, invoices, invoice books,
credit notes, credit ledgers, usage events and audit entries (WER-15). Every amount is a string at the currency's exact minor-unit scale;
`std.json` performs all encoding/parsing and its typed structs use `deny_unknown_fields`
(unknown or duplicate object keys are refused as `std.json.Bad`).

```blood
@derive(Copy, Eq, Show)
pub enum WireError {
    CurrencyMismatch
    InvalidStatus
}
```

```blood
pub const MAX_DECODE_BYTES: u64 = 4194304u64
```

All encoders are infallible and carry a T1 `ensures` that the output is a JSON object
(`starts_with("{") && ends_with("}")`). Decoders list `std.json.Bad` plus the semantic errors
they can raise. Every public decoder rejects an input longer than `MAX_DECODE_BYTES`
(4 MiB) with `std.Malformed` before `std.json.decode` runs; encoders are uncapped, so a
document larger than the cap must be split at the application boundary.

| Signature | Description |
|---|---|
| `pub fn encode_money<C>(m: weregild.money.Money<C>) -> str` | Encodes `{"schema":1,"currency":"EUR","amount":"12.34"}` with the schema version first. |
| `pub fn decode_money<C>(json: str, move cur: C) -> weregild.money.Money<C> fails { std.json.Bad, WireError, std.Malformed, std.Overflow, decimal.InvalidScale, decimal.Inexact }` | Decodes a money object; the JSON currency must equal `cur.code()`; a missing, non-integer (a string `"1"` included) or unknown (`0`, `-1`, `2`, ...) `schema` version fails `std.Malformed`. |
| `pub fn encode_line_item<C>(item: weregild.invoice.LineItem<C>) -> str` | Encodes `{"schema":1,"description":"...","quantity":"2.5","unit_price":<money>,"vat_bps":2000}` with the schema version first (the unit price is a money document too). |
| `pub fn decode_line_item<C>(json: str, move cur: C) -> weregild.invoice.LineItem<C> fails { std.json.Bad, WireError, std.Malformed, std.Overflow, decimal.InvalidScale, decimal.Inexact }` | Decodes a line item into `C`; the unit-price currency must equal `cur.code()`; `vat_bps > u32::MAX` is `std.Malformed`; a missing, non-integer or unknown `schema` version on the line item or its money fails `std.Malformed`. |
| `pub fn encode_totals<C>(t: weregild.invoice.Totals<C>) -> str` | Encodes `{"schema":1,"currency":"EUR","subtotal":"12.34","tax":"2.47","total":"14.81"}` with the schema version first. |
| `pub fn decode_totals<C>(json: str, move cur: C) -> weregild.invoice.Totals<C> fails { std.json.Bad, WireError, std.Malformed, std.Overflow, decimal.InvalidScale, decimal.Inexact }` | Decodes totals into `C`; currency must match; a missing, non-integer or unknown `schema` version fails `std.Malformed`. |
| `pub fn encode_invoice<C>(inv: weregild.invoice.Invoice<C>) -> str` | Encodes `{"schema":1,"number":"INV-000001","status":"Issued","currency":"EUR","lines":[...]}` with the schema version first (every line and unit price is a versioned document too). |
| `pub fn decode_invoice<C>(json: str, move cur: C) -> weregild.invoice.Invoice<C> fails { std.json.Bad, WireError, std.Malformed, std.Overflow, decimal.InvalidScale, decimal.Inexact }` | Decodes an invoice; top-level and every line currency must match `cur.code()`; unknown status fails `WireError.InvalidStatus`; a missing, non-integer or unknown `schema` version on the invoice, a line or its unit price fails `std.Malformed`. |
| `pub fn encode_credit_note<C>(note: weregild.credit.CreditNote<C>) -> str` | Encodes `{"schema":1,"number":"CN-000001","invoice_number":"INV-000001","status":"Issued","currency":"EUR","lines":[...]}` with the schema version first (every line and unit price is a versioned document too). |
| `pub fn decode_credit_note<C>(json: str, move cur: C) -> weregild.credit.CreditNote<C> fails { std.json.Bad, WireError, std.Malformed, std.Overflow, decimal.InvalidScale, decimal.Inexact }` | Decodes a credit note; currencies must match `cur.code()`; unknown status fails `WireError.InvalidStatus`; a missing, non-integer or unknown `schema` version on the note, a line or its unit price fails `std.Malformed`. |
| `pub fn encode_credit_ledger<C>(ledger: weregild.credit.CreditLedger<C>) -> str` | Encodes `{"schema":1,"seq":0,"credited":[{"invoice_number":"...","gross":<money>,"credited":<money>}],"journal":[{"key":"...","note":<credit note>}]}` with the schema version first. |
| `pub fn decode_credit_ledger<C>(json: str, move cur: C) -> weregild.credit.CreditLedger<C> fails { std.json.Bad, WireError, std.Malformed, std.Overflow, decimal.InvalidScale, decimal.Inexact }` | Rebuilds the counter, credited views and journal; duplicate keys, duplicate invoice numbers or credited above gross fail `std.Malformed`; a missing, non-integer or unknown `schema` version on the ledger, a credited money value or a journal note fails `std.Malformed`. |
| `pub fn encode_usage_event(event: weregild.usage.UsageEvent) -> str` | Encodes `{"schema":1,"id":"...","metric":"...","quantity":"3.50","at":1700000000}` with the schema version first. |
| `pub fn decode_usage_event(json: str) -> weregild.usage.UsageEvent fails { std.json.Bad, std.Malformed, std.Overflow, decimal.Inexact, weregild.usage.UsageError }` | Decodes and validates through `UsageEvent.new`; a missing, non-integer or unknown `schema` version fails `std.Malformed`. |
| `pub fn encode_audit_entry(entry: weregild.AuditEntry) -> str` | Encodes `{"schema":1,"seq":0,"prev":"<64 hex>","hash":"<64 hex>","payload_hash":"<64 hex>"}` with the schema version first. |
| `pub fn decode_audit_entry(json: str) -> weregild.AuditEntry fails { std.json.Bad, std.Malformed, merkle.Error }` | Decodes an audit entry; digest fields must be 64 valid hex digits; input over 4 MiB or a missing, non-integer or unknown `schema` version fails `std.Malformed`. |
| `pub fn encode_aging_report(report: weregild.AgingReport) -> str` | Encodes `{"schema":1,"as_of":"2026-06-01","buckets":[{"label":"current","count":0,"outstanding_minor":0},...],"total_minor":0}` with the schema version first and the five buckets in fixed order. |
| `pub fn decode_aging_report(json: str) -> weregild.AgingReport fails { std.json.Bad, std.Malformed }` | Decodes an ageing report, refusing any document that contradicts WER-40: a malformed `as_of`, an unknown/duplicate/reordered bucket label, a negative outstanding or total, a bucket sum different from `total_minor`, a wrong bucket count, a missing/extra field, or a missing, non-integer (a string `"1"` included) or unknown (`0`, `-1`, `2`, ...) `schema` version, which fails `std.Malformed`. Round trip is exact. |
| `pub fn encode_reconciliation(recon: weregild.Reconciliation) -> str` | Encodes `{"schema":1,"settlements":[{"number":"INV-1","gross_minor":10000,"paid_minor":4000,"outstanding_minor":6000}],"unapplied_minor":0}` with the schema version first and settlements in input order. |
| `pub fn decode_reconciliation(json: str) -> weregild.Reconciliation fails { std.json.Bad, std.Malformed }` | Decodes a settlement journal, refusing any document the store would refuse (WER-34, WER-38): an empty or duplicate settlement number, a negative gross/paid/unapplied amount, a paid amount above the gross, an outstanding amount that is not `gross_minor - paid_minor`, a missing/extra field or a wrong type; a missing, non-integer (a string `"1"` included) or unknown (`0`, `-1`, `2`, ...) `schema` version fails `std.Malformed`. Round trip is exact. |
| `pub fn encode_settled_journal(journal: weregild.SettledJournal) -> str` | Encodes `{"schema":1,"settlements":[{"number":"INV-1","gross_minor":10000,"paid_minor":4000,"outstanding_minor":6000}],"unapplied_minor":0,"fees":[{"invoice_number":"INV-1","fee_minor":30}]}` with the schema version first and settlements and fees in input order. |
| `pub fn decode_settled_journal(json: str) -> weregild.SettledJournal fails { std.json.Bad, std.Malformed }` | Decodes a settled journal, refusing any document the store would refuse (WER-34, WER-38): every settlement rule of `decode_reconciliation` (an empty or duplicate settlement number, a negative gross, paid or unapplied amount, a paid amount above the gross, an outstanding amount that is not `gross_minor - paid_minor`), a negative fee, an empty or duplicate fee invoice number, a fee naming an invoice absent from the settlements, an input over 4 MiB, a missing/extra field or a wrong type; a missing, non-integer (a string `"1"` included) or unknown (`0`, `-1`, `2`, ...) `schema` version fails `std.Malformed`. Both duplicate checks use `std.Set`, so decoding is linear. Round trip is exact. |

---

## weregild.pdf

From-scratch minimal PDF 1.7 writer in package `weregild.pdf` (pure, `caps: []`): A4 pages
with Helvetica text, a structured invoice table, pagination, a classic xref table with exact
byte offsets, a trailer and `%%EOF`. No binary float.

### Document types (`write.blood` and `layout.blood`)

```blood
pub struct InvoiceLine {
    pub description: str
    pub qty: str
    pub unit_price: str
    pub amount: str
}

pub const ROWS_PER_PAGE: u64 = 32u64

pub struct InvoiceDoc {
    pub number: str,
    pub seller: str,
    pub buyer: str,
    pub currency: str,
    pub lines: Vec<str>,
    pub subtotal: str,
    pub tax: str,
    pub total: str,
    pub date: str = "",
    pub footer: str = "",
    pub items: Vec<InvoiceLine> = [],
    pub title: str = "",
    pub reference: str = ""
}

pub struct CreditNoteDoc {
    pub number: str,
    pub invoice_number: str,
    pub seller: str,
    pub buyer: str,
    pub currency: str,
    pub lines: Vec<str>,
    pub subtotal: str,
    pub tax: str,
    pub total: str,
    pub date: str = "",
    pub footer: str = "",
    pub items: Vec<InvoiceLine> = []
}
```

`lines` render in the description column; non-empty `items` populate the four-column table
(description, qty, unit price, amount). `date`, `footer`, `items`, `title` and `reference`
default to empty; an empty `title` renders the `INVOICE` banner, a `reference` adds
`Credits invoice: <number>` to the date line.

| Signature | Description |
|---|---|
| `pub fn escape_pdf_text(text: str) -> str` | Escapes a PDF literal string: backslash, both parentheses, and newline/CR/tab are backslash-escaped; other bytes (including UTF-8) pass through. |
| `pub fn bytes_to_str(bytes: [u8]) -> str fails { std.Malformed }` | Decodes PDF bytes back to text when they are valid UTF-8. |
| `pub fn text_page(lines: [str]) -> Vec<u8>` | Produces a valid one-page PDF 1.7 with one text line per entry of `lines`. |
| `pub fn text_pages(pages: Vec<Vec<str>>) -> Vec<u8>` | Produces a valid multi-page PDF 1.7 with one page per entry of `pages`, each page carrying one text line per entry of that page's slice (the same layout as `text_page`). |
| `pub fn render_invoice(invoice: InvoiceDoc) -> Vec<u8>` | Renders an `InvoiceDoc` as a laid-out PDF 1.7 invoice, paginating at `ROWS_PER_PAGE` rows per page. |
| `pub fn render_credit_note(note: CreditNoteDoc) -> Vec<u8>` | Renders a `CreditNoteDoc` through the invoice layout with a `CREDIT NOTE` banner, a `CREDIT NOTE: <number>` header and a `Credits invoice: <invoice_number>` reference on the date line. |
| `pub fn text_width(text: str, size: u64) -> u64` | Deterministic conservative text width in points (7/10 em per byte, integer only). |
| `pub fn clip_text(text: str, max_chars: u64) -> str` | Clips to `max_chars` Unicode code points; when clipping, keeps `max_chars - 3` code points plus `"..."`. |
| `pub fn page_count_for_rows(row_count: u64) -> u64` | Number of pages for `row_count` invoice rows (`1` for zero rows). |
| `pub fn layout_invoice(invoice: InvoiceDoc) -> Vec<str>` | Lays out a whole invoice into one PDF content stream per page. |

Pagination: 32 rows per page; page 1 has the full header (number, optional date, seller,
buyer, currency, table header), later pages a compact `Invoice <number> (continued)` header;
the totals block appears only on the final page; every page carries `Page N of M`; the
optional footer is repeated on every page.

---

## weregild.billing

Pure billing-run orchestrator (`caps: []`) composing invoice, idempotency, audit and PDF
rendering.

```blood
pub const weregild.billing.VERSION: str = "0.1.1"
pub const SELLER: str = "Weregild Seller Ltd"

@derive(Copy, Eq)
pub struct BillingPeriod { pub start_day: i64, pub end_day: i64 }

pub struct BillingCustomer {
    pub name: str
    pub vat_country: weregild.vat.EuCountry
    pub treatment: weregild.vat.VatTreatment
}

pub struct BillingRequest<C: weregild.currency.Currency + std.Copy> {
    pub number: str
    pub customer: BillingCustomer
    pub subscription_line: Option<weregild.invoice.LineItem<C>>
    pub usage_lines: Vec<weregild.invoice.LineItem<C>>
    pub period: BillingPeriod
}

pub struct BillingOutcome<C: weregild.currency.Currency + std.Copy> {
    pub outcome: weregild.invoice.Outcome<C>
    pub totals: weregild.invoice.Totals<C>
    pub audit: weregild.AuditLog
    pub pdf: Vec<u8>
}
```

| Signature | Description |
|---|---|
| `pub fn draft_invoice<C>(move request: BillingRequest<C>, move cur: C) -> weregild.invoice.Invoice<C>` | Builds the Draft invoice: subscription line first (when present), then usage lines in order, each with its VAT rate normalised by the customer treatment (reverse charge/export/exemption -> `0`). |
| `pub fn derive_key(customer: BillingCustomer, period: BillingPeriod) -> weregild.invoice.IdempotencyKey` | Deterministic key `billing:<name>:<start_day>:<end_day>`. |
| `pub fn invoice_doc<C>(invoice: weregild.invoice.Invoice<C>, seller: str, buyer: str) -> weregild.pdf.InvoiceDoc fails { decimal.InvalidScale, std.Overflow }` | Maps an invoice to the PDF document struct: one text line per invoice line plus exact formatted totals. |
| `pub fn credit_note_doc<C>(note: weregild.credit.CreditNote<C>, seller: str, buyer: str) -> weregild.pdf.CreditNoteDoc fails { decimal.InvalidScale, std.Overflow }` | Maps a credit note to the PDF document struct: one text line per credited line (`description qty x unit = net`) plus the exact formatted note totals and the credited invoice number. |
| `pub struct StatementDoc { pub customer: str, pub as_of: str, pub currency: str, pub lines: Vec<str>, pub totals: Vec<str> }` | A customer statement: the escaped customer header, the statement date and currency, one settlement row per `Settlement` and the ageing totals. |
| `pub fn statement_doc<C>(customer: str, recon: weregild.Reconciliation, report: weregild.AgingReport, move cur: C) -> StatementDoc fails { std.Malformed, decimal.InvalidScale }` | Builds the statement: one line per settlement (`NUMBER gross=... paid=... outstanding=...` in the currency's minor-unit format), one line per ageing bucket (`label: AMOUNT (count)`), `Total outstanding: ...` from the ageing report and `Unreconciled: ...` from the reconciliation's unapplied amount. Free-text fields (customer, invoice numbers, bucket labels) are escaped with `weregild.pdf.escape_pdf_text`; a control character, an empty or over-long field, a malformed `as_of`, an ageing report whose buckets do not sum to `total_minor` and a reconciliation whose settlements' outstanding sum differs from that `total_minor` fail `std.Malformed`. |
| `pub fn render_statement(doc: StatementDoc) -> Vec<u8>` | Renders the statement (`STATEMENT` banner, customer, date, currency, settlement rows, totals) as a valid PDF 1.7, paginated at `weregild.pdf.ROWS_PER_PAGE` text lines per page through `weregild.pdf.text_pages`. |
| `pub fn statement_text(doc: StatementDoc) -> str` | The plain-text form of the statement: the same header, rows and totals, each line ending in `\n`. |
| `pub fn settlement_statement_text(journal: weregild.SettledJournal) -> str` | The settlement statement of a settled journal (`WER-38`, `WER-34`): a `SETTLEMENT STATEMENT` banner and `Currency: EUR` header, one line per settlement (`NUMBER gross=... paid=... outstanding=... fee=...`, the fee being the `FeeRecord` recorded for that invoice and `0.00` when the settlement has none), a `Totals:` line summing gross, paid, outstanding and fees over every settlement, and the `Unapplied:` line. Amounts are the statement's EUR `Money.format` text, every line ends in `\n`, pure and deterministic, and the running totals saturate at the `i64` bounds rather than trapping. An empty journal prints the header, zero totals and the unapplied amount. |
| `pub fn encode_statement(doc: StatementDoc) -> str` | Encodes a statement as `{"schema":1,"customer":"...","as_of":"YYYY-MM-DD","currency":"EUR","lines":[...],"totals":[...]}` with the schema version first and every field carried exactly as the document holds it; re-encoding a decoded statement is byte-identical (`WER-34`, `WER-40`). |
| `pub fn decode_statement(json: str) -> StatementDoc fails { std.json.Bad, std.Malformed }` | Decodes a statement wire payload back into `StatementDoc`. An empty or over-200-byte customer, a control character in the customer or any line, a malformed `as_of` date, an unknown currency code, a document over 4 MiB and a missing, non-integer (a string `"1"` included) or unknown (`0`, `-1`, `2`, ...) `schema` version fail `std.Malformed`; malformed JSON, a missing or extra field and a wrong field type fail `std.json.Bad` (`WER-34`, `WER-40`). |
| `pub fn run<C>(mut book: weregild.invoice.InvoiceBook<C>, request: BillingRequest<C>, key: weregild.invoice.IdempotencyKey) -> BillingOutcome<C> fails { weregild.invoice.InvoiceError, decimal.InvalidScale, std.Overflow }` | Runs one billing cycle: build Draft, issue under the idempotency book (empty key -> `derive_key`), compute totals, append two audit entries and render the PDF. Replay returns the recorded invoice with byte-identical audit/PDF. |

`run` audit payloads are deterministic: `invoice <number> created` and `invoice <number>
issued <Money.format(total)>`.

### Single-writer lock (`weregild.store`)

| Signature | Description |
|---|---|
| `pub fn lock_exclusive(path: str) -> StoreGuard needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Opens or creates `<path>.oslock` and takes a non-blocking exclusive OS advisory lock (`FlockMode.ExclusiveNonBlocking`); a competing holder fails `std.Malformed` (`IoKind.WouldBlock`). The kernel releases it on process death. Independent from `<path>.lock`. |
| `pub fn unlock_exclusive(move guard: StoreGuard) -> () needs { std.sys.Fs } fails { std.sys.IoError }` | Releases the OS advisory lock (`FlockMode.Unlock`) and closes its descriptor. |
| `pub fn acquire_lock(path: str) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Creates `<path>.lock` with an exclusive create and writes a holder token (`pid=… nonce=…`); a live lock fails `std.Malformed`. The eleven `*_locked` writers listed below take it; the plain `save_*` writers do not (`WER-39`). |
| `pub fn release_lock(path: str) -> () needs { std.sys.Fs } fails { std.sys.IoError }` | Removes the lock file; releasing when none exists succeeds. |
| `pub fn lock_is_held(path: str) -> bool needs { std.sys.Fs }` | True when `<path>.lock` exists. |
| `pub fn acquire_lock_ttl(path: str, ttl_ms: u64) -> () needs { std.sys.Fs, std.sys.Clock } fails { std.sys.IoError, std.Malformed }` | Like `acquire_lock` but records the creation wall time (`std.time.wall_ns`) in the lock file and steals a lock whose recorded age exceeds `ttl_ms`; a lock without a readable `created_ns` record or younger than `ttl_ms` fails `std.Malformed`. The steal is not atomic (see `docs/LIMITS.md` §10). |
| `pub fn save_invoice_locked<C>(path: str, invoice: weregild.invoice.Invoice<C>) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | `save_invoice` under `<path>.lock`; a held lock fails `std.Malformed` without touching the document and the lock is released on success and failure. |
| `pub fn save_book_locked<C>(path: str, book: weregild.invoice.InvoiceBook<C>) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | `save_book` under `<path>.lock`. |
| `pub fn save_credit_ledger_locked<C>(path: str, ledger: weregild.credit.CreditLedger<C>, move cur: C) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | `save_credit_ledger` under `<path>.lock`. |
| `pub fn save_events_locked(path: str, events: Vec<weregild.usage.UsageEvent>) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | `save_events` under `<path>.lock`. |
| `pub fn save_audit_locked(path: str, log: weregild.AuditLog) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | `save_audit` under `<path>.lock`. |
| `pub fn append_audit_locked(path: str, log: weregild.AuditLog) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed, StoreError }` | `append_audit` under `<path>.lock`. |
| `pub fn save_invoice_with_audit_locked<C>(path: str, invoice: weregild.invoice.Invoice<C>, entries: Vec<weregild.AuditEntry>, payloads: Vec<str>) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | `save_invoice_with_audit` under `<path>.lock`. |
| `pub fn save_anchor_locked(path: str, anchor: weregild.Anchor) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | `save_anchor` under `<path>.lock`. |
| `pub fn save_reconciliation_locked<C>(path: str, recon: weregild.Reconciliation, move cur: C) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | `save_reconciliation` under `<path>.lock`. |
| `pub fn save_refund_journal_locked<C>(path: str, journal: weregild.RefundJournal, move cur: C) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | `save_refund_journal` under `<path>.lock`. |
| `pub fn save_settled_journal_locked<C>(path: str, journal: weregild.SettledJournal, move cur: C) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | `save_settled_journal` under `<path>.lock`. |
| `pub fn save_statement_locked(path: str, doc: weregild.billing.StatementDoc) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | `save_statement` under `<path>.lock`. |

---

## weregild.store

Durable, deterministic, atomic file persistence adapter (`caps: [.Fs, .Clock]`). File format and
recovery contract are documented in [STORE.md](STORE.md); the on-disk header is
`WEREGILD-STORE<TAB>1` with tab-separated sections `@invoice`, `@book`, `@events`,
`@audit`, `@credit`, `@recon`, `@refunds`, `@settled` and `@statement`. External audit anchors use a separate four-line file, header
`WEREGILD-ANCHOR<TAB>1` (`HEAD`, `SIZE`, `MAC` rows).
Documents over 16 MiB, lines over 128 KiB and escaped text fields over 64 KiB are refused
with `std.Malformed`; declared section counts are range-checked before arithmetic so a
hostile `LINES`/`COUNT` value cannot overflow. Saves enforce the field bound before writing.

```blood
pub const weregild.store.VERSION: str = "0.1.1"

@derive(Copy, Eq, Show)
pub enum StoreError { Tampered }

pub struct AuditFile {
    pub entries: Vec<weregild.AuditEntry>,
    pub payloads: Vec<str>
}
```

| Signature | Description |
|---|---|
| `pub fn save_invoice<C>(path: str, invoice: weregild.invoice.Invoice<C>) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Writes the `@invoice` section atomically. |
| `pub fn load_invoice<C>(path: str, move cur: C) -> weregild.invoice.Invoice<C> needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Loads an invoice; its stored currency must match `cur`. |
| `pub fn save_credit_note<C>(path: str, note: weregild.credit.CreditNote<C>) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Writes the `@note` section (currency, number, credited invoice number, status, lines) atomically. |
| `pub fn load_credit_note<C>(path: str, move cur: C) -> weregild.credit.CreditNote<C> needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Loads a credit note from a `@note` section; its stored currency must match `cur`, and a document without that section fails `std.Malformed`. |
| `pub fn save_events(path: str, events: Vec<weregild.usage.UsageEvent>) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Writes the `@events` section atomically. |
| `pub fn load_events(path: str) -> Vec<weregild.usage.UsageEvent> needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Loads events (validation included). |
| `pub fn save_audit(path: str, log: weregild.AuditLog) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Writes the `@audit` section atomically after checking the chain. |
| `pub fn append_audit(path: str, log: weregild.AuditLog) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed, StoreError }` | Appends entries beyond the stored prefix (creating the file when absent); the stored prefix must match `log` entry for entry. |
| `pub fn load_audit(path: str) -> Vec<weregild.AuditEntry> needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed, StoreError }` | Loads entries and re-verifies the chain against its payloads. |
| `pub fn load_audit_payloads(path: str) -> Vec<str> needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed, StoreError }` | Loads payloads and re-verifies the chain. |
| `pub fn load_audit_checked(path: str) -> AuditFile needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed, StoreError }` | Loads entries and payloads together with chain verification. |
| `pub fn verify_audit_file(path: str) -> bool needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Returns `true` when the stored audit chain verifies, `false` when tampered. |
| `pub fn save_invoice_with_audit<C>(path: str, invoice: weregild.invoice.Invoice<C>, entries: Vec<weregild.AuditEntry>, payloads: Vec<str>) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Writes `@invoice` then `@audit` atomically; both must be well formed and the chain must verify. |
| `pub fn save_book<C>(path: str, book: weregild.invoice.InvoiceBook<C>) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Writes the `@book` section atomically: currency code, sequence counter, journal entries in application order and the current invoice body. |
| `pub fn load_book<C>(path: str, move cur: C) -> weregild.invoice.InvoiceBook<C> needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Loads a book; the stored currency code must match `cur`; a structurally tampered file or duplicate journal key fails `std.Malformed`. |
| `pub fn save_credit_ledger<C>(path: str, ledger: weregild.credit.CreditLedger<C>, move cur: C) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Writes the `@credit` section atomically: currency code, number counter, credited-invoice views (number, gross cap, credited total) and journal entries with their notes and lines. |
| `pub fn load_credit_ledger<C>(path: str, move cur: C) -> weregild.credit.CreditLedger<C> needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Loads a credit ledger; the stored code must match `cur`; tampered views or notes, duplicate keys or a counter at `u64::MAX` fail `std.Malformed`. |
| `pub fn save_refund_journal<C>(path: str, journal: weregild.RefundJournal, move cur: C) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Writes the `@refunds` section atomically: currency code, unapplied total, one `SETTLE` row per settlement and one `REFUND` row per refund record (invoice, amount, reason, date) in input order. Refuses a settlement with a negative gross, paid outside `0..=gross`, outstanding not `gross - paid`, an empty or duplicate invoice number; a refund record with an empty invoice number, non-positive amount, invalid reason or non-calendar date; and a negative unapplied total (`WER-36`). |
| `pub fn load_refund_journal<C>(path: str, move cur: C) -> weregild.RefundJournal needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Loads a refund journal from an `@refunds` section; the stored currency code must match `cur`, and a corrupt or truncated file, a count mismatch, a duplicate settlement invoice, an invalid date or reason, a non-positive refund amount or an unparseable amount fails `std.Malformed` (`WER-36`). |
| `pub fn save_settled_journal<C>(path: str, journal: weregild.SettledJournal, move cur: C) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Writes the `@settled` section atomically: currency code, unapplied total, one `SETTLE` row per settlement and one `FEE` row per fee record (invoice, fee minor) in input order. Refuses a settlement with a negative gross, paid outside `0..=gross`, outstanding not `gross - paid`, an empty or duplicate invoice number; a fee record with an empty invoice number, a negative fee, an invoice absent from the settlements or a duplicate fee invoice; and a negative unapplied total (`WER-38`). |
| `pub fn load_settled_journal<C>(path: str, move cur: C) -> weregild.SettledJournal needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Loads a settled journal from an `@settled` section; the stored currency code must match `cur`, and a corrupt or truncated file, a `SETTLES`/`FEES` count mismatch, a duplicate settlement invoice, an outstanding not equal to `gross - paid`, a negative or unparseable amount, a fee invoice absent from the settlements or a duplicate fee invoice fails `std.Malformed` (`WER-38`). |
| `pub fn save_statement(path: str, doc: weregild.billing.StatementDoc) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Writes the `@statement` section atomically: one line carrying the JSON wire form from `weregild.billing.encode_statement`. The JSON is checked through `decode_statement` before writing, so a customer, `as_of` date, currency code or control byte the codec refuses, and a JSON line past the store cap, fail `std.Malformed` (`WER-26`, `WER-34`, `WER-40`). |
| `pub fn load_statement(path: str) -> weregild.billing.StatementDoc needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Loads a statement from an `@statement` section and decodes it through `weregild.billing.decode_statement`; a missing header or section, a section with zero or extra rows, malformed or non-JSON text, a bad `as_of` date, an unknown currency code, a control byte, a missing or extra field and an over-cap document fail `std.Malformed` (`WER-26`, `WER-34`, `WER-40`). |
| `pub fn save_anchor(path: str, anchor: weregild.Anchor) -> () needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Writes an external audit anchor atomically in the four-line format `WEREGILD-ANCHOR<TAB>1` / `HEAD<TAB><64 hex>` / `SIZE<TAB><u64>` / `MAC<TAB><64 hex>` (file <= 512 bytes, line <= 128 bytes). |
| `pub fn load_anchor(path: str) -> weregild.Anchor needs { std.sys.Fs } fails { std.sys.IoError, std.Malformed }` | Loads an anchor, rejecting wrong magic/version, line count, line/file size, non-hex or non-canonical digest hex and bad size text with `std.Malformed`. The mac is **not** re-verified on load: callers confirm with `weregild.Anchor.verify(anchor, log, key)`. |

Every write uses `std.sys.Fs.write_durable` with `std.os.SyncMode.Stable` (sibling temp +
file sync + rename + directory sync); WER-26 covers crash prefixes and temp-file cleanup.
Anchor files use the same durable write path.

---

## weregild.cli

aorte command edge in package `weregild.cli`. Declares capabilities
`.Clock, .Env, .Fs, .Process, .Stdio, .Tty`; its dependencies are `weregild`, `weregild.pdf`,
`weregild.billing`, `decimal`, `aorte` and `weregild.store` (the last one declared with
`.Fs, .Clock`).

```blood
@derive(cli.Command)
@cli.Command(name: "weregild", about: "Billing and invoicing CLI", version: "0.1.1")
pub enum Command {
    Version,
    Tax { net: str, country: str, category: str },
    Fx { amount: str, from: str, to: str },
    Invoice { out: str, number: str, total: str },
    Einvoice { .. },
    Credit { .. },
    Reconcile { .. },
    Refund { .. },
    Journal { .. },
    Aging { .. },
    Statement { .. },
    Settlement { .. },
}

pub fn main() -> u8 needs { std.sys.Env, std.sys.Stdio, std.sys.Fs }
```

| Subcommand | Behaviour |
|---|---|
| `weregild version` | Prints `weregild 0.1.1` (from `weregild.VERSION`). |
| `weregild tax <net> <country> <category>` | Parses `net` as EUR (exact `Money.parse`), resolves the country code (EU-27, `EL` for Greece) and category (`standard`, `reduced`, `super_reduced`, `parking`, `zero`, `exempt`), computes `tax.breakdown` with HalfEven and prints `tax: net=EUR ... rate=...% tax=EUR ... gross=EUR ... country=... category=...`. Unknown country/category, unparseable/too-precise/out-of-range amount, or a member state with no rate for the category prints a `tax error: ...` line and exits `1` (see [ERRORS.md](ERRORS.md)). |
| `weregild fx <amount> <from> <to>` | Converts through `FxTable.reference()` and EUR using HalfEven (`fx_to_eur` / `fx_from_eur`), prints `fx: <amount> <from> -> <formatted target>`. Unknown source/target currency, bad amount, zero rate or overflow prints an `fx error: ...` line and exits `1`. |
| `weregild einvoice [--out PATH] [--number INV-2026-001] [--net 144.00] [--seller NAME] [--seller-vat ID] [--seller-country FR] [--buyer NAME] [--buyer-vat ID] [--buyer-country DE] [--date 2026-12-31]` | Builds a one-line issued invoice (VAT 20%) and renders it as UBL 2.1 XML through `weregild.einvoice.to_ubl`; writes the XML to `--out` atomically or prints it on stdout. Refuses a bad net, a malformed date, a blank party field and characters XML forbids, each with an `einvoice error:` line and exit 1. |
| `weregild einvoice-import --file PATH [--json] [--out PATH] [--save PATH]` | Reads a UBL 2.1 `Invoice` or `CreditNote` document with `weregild.einvoice.parse_ubl` / `parse_ubl_credit_note` and prints one summary line (`invoice: INV-000001 date=2026-12-31 currency=EUR lines=3 subtotal=EUR 179.96 tax=EUR 34.99 total=EUR 214.95 seller=… buyer=…`, or `credit note: CN-000001 invoice=INV-000001 date=… currency=EUR lines=1 total=EUR 23.99 seller=… buyer=…`). `--json` prints the `weregild.wire` document instead and `--out` writes whichever text to a path atomically (`wrote e-invoice import to PATH`). `--save` writes the invoice into a `weregild.store` invoice file at that path with `weregild.store.save_invoice` (`saved invoice INV-… to PATH`) and takes precedence over the printed output; a `CreditNote` document is refused there (a store file holds an invoice), as is an unwritable path (`cannot write`). A missing `--file`, an unreadable file and every `UblError` print an `einvoice-import error:` line on stderr and exit 1 (the currency is fixed to EUR, like the other commands). |
| `weregild store-save-invoice --ubl PATH --out PATH` | Reads a UBL 2.1 `Invoice` document and writes it into a `weregild.store` invoice file (`weregild.store.save_invoice`), printing `saved invoice INV-… to PATH`. A missing `--ubl`/`--out`, an unreadable document, a non-invoice root (a `CreditNote` included) and an unwritable path print a `store-save-invoice error:` line on stderr and exit 1. |
| `weregild store-show-invoice --file PATH [--json] [--out PATH]` | Reads a weregild store invoice file with `weregild.store.load_invoice` and prints one summary line (`invoice: INV-000001 status=Issued currency=EUR lines=3 subtotal=EUR 179.96 tax=EUR 34.99 total=EUR 214.95`) or, with `--json`, the `weregild.wire` document; `--out` writes whichever text to a path atomically (`wrote store invoice view to PATH`). A missing `--file`, an unreadable file and a file that is not a store invoice in EUR print a `store-show-invoice error:` line on stderr and exit 1. |
| `weregild store-save-credit-note --ubl PATH --out PATH` | Reads a UBL 2.1 `CreditNote` document and writes it into a weregild store note file (`weregild.store.save_credit_note`), printing `saved credit note CN-… to PATH`. Missing `--ubl`/`--out`, an unreadable document and a document that is not a credit note the importer accepts print a `store-save-credit-note error:` line on stderr and exit 1. |
| `weregild store-show-credit-note --file PATH [--json] [--out PATH]` | Reads a weregild store credit note file with `weregild.store.load_credit_note` and prints one summary line (`credit note: CN-000001 invoice=INV-000001 status=Issued currency=EUR lines=1 total=EUR 23.99`), the wire JSON with `--json`, or writes whichever to `--out` atomically. A missing `--file`, an unreadable file and a file that is not a store credit note in EUR print a `store-show-credit-note error:` line and exit 1. |
| `weregild store-import-invoice --ubl PATH --book PATH` | Reads a UBL 2.1 `Invoice` document and adopts it as the current invoice of the weregild store book at `--book` (`weregild.store.load_book` + `InvoiceBook.rebind` when the file exists, so the number sequence counter and the applied-key journal carry over; a fresh `InvoiceBook.new` when it does not), saving it with `weregild.store.save_book` and printing `book: adopted INV-… sequence=N applied=M in PATH`. Missing paths, an unreadable document, a non-invoice root and a file that is not a store book print a `store-import-invoice error:` line on stderr and exit 1. |
| `weregild audit-verify --file PATH` | Reads a weregild store file carrying an audit chain with `weregild.store.load_audit_checked` (which re-derives the chain from the stored payloads) and prints `audit: entries=2 payloads=2 verified=true head=<64 hex>` (or `head=none` for an empty chain). A missing `--file`, an unreadable file and a file without an audit chain print an `audit-verify error:` line and exit 1, and so does a chain that does not verify against its payloads (`the audit chain does not verify against its payloads (tampered)`). |
| `weregild store-show-book --file PATH [--json] [--out PATH]` | Loads a weregild store book file (`weregild.store.load_book`) and prints either its summary `book: current=INV-2026-401 status=Issued seq=0 applied=0 lines=1 subtotal=EUR 137.50 tax=EUR 27.50 total=EUR 165.00` (current invoice number, status, line count and totals, the number-sequence counter and the count of applied idempotency keys) or, with `--json`, the wire JSON of the book (`weregild.wire.encode_book`). `--out PATH` writes the view to a file and prints `wrote store book view to PATH`. A missing `--file`, an unreadable file and a file that is not a store book in EUR print a `store-show-book error:` line and exit 1. |
| `weregild audit-append --file PATH --payload TEXT` | Extends a weregild store audit chain file with one payload: an existing chain is loaded and verified, rebuilt payload by payload into a `weregild.AuditLog`, extended with `--payload` and written back through `weregild.store.append_audit` (a missing file starts a new chain). Prints the same summary line as `audit-verify`: `audit: entries=3 payloads=3 verified=true head=<hex>`. A missing `--file` or `--payload`, a file holding any section other than the audit chain (rewriting it would drop those sections), a tampered chain and a payload too large to store print an `audit-append error:` line and exit 1. The whole read-modify-write runs under the store single-writer lock (`<file>.lock`): a concurrent append refuses with `the store file is locked by another writer` instead of dropping a payload, and the lock is released on both success and failure. |
| `weregild export-ubl-credit-note --file PATH [--seller NAME --seller-vat ID --seller-country XX] [--buyer ...] [--date YYYY-MM-DD] [--out PATH]` | Loads a weregild store credit note file (`weregild.store.load_credit_note`) and renders it as a UBL 2.1 CreditNote document (`weregild.einvoice.to_ubl_credit_note`) with the given parties and issue date (same defaults as `export-ubl`). Prints the XML, or writes it to `--out PATH` and prints `wrote credit note XML to PATH`; the document is read back by `weregild einvoice-import --file PATH`. A missing `--file`, a file that is not a store credit note in EUR, a blank number or referenced invoice number, a blank party field, an invalid issue date, a void or empty note and an XML-forbidden character print an `export-ubl-credit-note error:` line and exit 1. |
| `weregild export-ubl --file PATH [--seller NAME --seller-vat ID --seller-country XX] [--buyer NAME --buyer-vat ID --buyer-country XX] [--date YYYY-MM-DD] [--out PATH]` | Loads a weregild store invoice file (`weregild.store.load_invoice`) and renders it as a UBL 2.1 Invoice document (`weregild.einvoice.to_ubl`) with the given parties and issue date (defaults `Weregild SARL`/`FR12345678901`/`FR`, `Client GmbH`/`DE987654321`/`DE`, `2026-12-31`). Prints the XML, or writes it to `--out PATH` and prints `wrote e-invoice XML to PATH`; the document is read back by `weregild einvoice-import --file PATH`. A missing `--file`, a file that is not a store invoice in EUR, a blank party field, an invalid issue date, a void or empty invoice and an XML-forbidden character print an `export-ubl error:` line and exit 1. |
| `weregild usage-invoice --events PATH [--metric M] [--tiers SPEC] [--mode graduated\|volume] [--number N] [--customer NAME] [--from T] [--to T] [--out PATH]` | Rates the wire usage events of `--events` exactly like `usage-rate` and turns the rated charge into the single usage line of one invoice issued through `weregild.billing.run` (French domestic customer, standard VAT rate, period from the window in days and 30 days when `--to` is omitted). Prints `usage-invoice: number=INV-2026-201 customer=Usage Co metric=api_calls events=4 quantity=150 charge=EUR 137.50 lines=1 subtotal=EUR 137.50 tax=EUR 27.50 total=EUR 165.00`; `--out PATH` writes the issued invoice as a weregild store invoice file that `weregild store-show-invoice --file PATH` reads back. A missing `--events`, `--number` or `--customer`, an unreadable file, a bad tier table, a malformed event and a window with no billable usage print a `usage-invoice error:` line and exit 1. |
| `weregild usage-rate --events PATH [--metric M] [--tiers SPEC] [--mode graduated\|volume] [--from T] [--to T]` | Reads a file holding one `weregild.wire` usage event per line, ingests each into a `weregild.usage.UsageLedger` (a repeated id with the same payload counts as a duplicate; the same id with a different payload is refused) and rates the metric over `[--from, --to)` with `UsageLedger.rollup` in EUR. `--tiers` is a comma-separated `up_to:price` table (`inf` for the unbounded tier, default `100:1.00,inf:0.75`), `--mode` is `graduated` (default) or `volume`. Prints `usage: metric=api_calls events=4 accepted=3 duplicate=1 quantity=150 tiers=2 lines=[EUR 100.00,EUR 37.50] charge=EUR 137.50`. A missing or unreadable `--events`, a malformed event line, a bad tier table or mode (a blank segment, a negative unit price, a non-positive or negative cap, a cap that does not increase on the previous one, a tier after `inf`), a conflicting duplicate and a non-integer or overflowing window print a `usage-rate error:` line and exit 1. |
| `weregild credit [--out PATH] [--pdf PATH] [--invoice INV-2026-001] [--number CN-2026-001] [--amount 24.00] [--gross 172.80]` | Issues a zero-VAT credit note and applies it to a fresh `CreditLedger` against the invoice gross, then prints `credit: invoice=… credited=… outstanding=…`; `--out` writes the ledger JSON (`weregild.wire.encode_credit_ledger`) and `--pdf` writes the credit note PDF (`render_credit_note`). An over-credit, a non-positive amount or a bad decimal fails with a `credit error:` line and exit 1. |
| `weregild reconcile --csv PATH [--locale en-US] [--invoices NUMBER:GROSS,...] [--fee-bps N]` | Reads a `date,amount,reference` bank-statement CSV, builds one zero-VAT `Issued` invoice per `NUMBER:GROSS` pair, settles the statement against them with `settle_with_fee` (the fee in basis points, HalfEven, 0 for none) and prints one `reconcile: NUMBER gross=… paid=… outstanding=…` line per invoice plus `reconcile: unapplied=…`. A missing or unreadable CSV, a malformed `--invoices` list, a non-numeric or above-10000 `--fee-bps`, a malformed or non-calendar statement row and a payment netting to zero fail with a `reconcile error:` line and exit 1. |
| `weregild invoice [--out PATH] [--number INV-2026-001] [--total 172.80]` | Renders a sample `InvoiceDoc` (seller `Weregild Seller Ltd`, buyer `Example Buyer SA`, EUR, two lines, subtotal `144.00`, tax `28.80`, total from `--total`) via `weregild.pdf.render_invoice`; writes the PDF to `--out` atomically (`std.sys.Fs.write_atomic`) or emits the raw bytes on stdout when `--out` is omitted. |
| `weregild refund [--invoice INV-2026-001] [--paid 100.00] [--gross 100.00] [--amount 25.00] [--reason TEXT] [--date 2026-12-31] [--out PATH] [--show]` | Builds a one-invoice `Reconciliation` (gross defaults to `--paid`, outstanding = gross - paid, unapplied 0), refunds `--amount` through `weregild.refund_recorded` with the trimmed `--reason` and `--date`, and prints `refund: invoice=… gross=… paid=… outstanding=… unapplied=…` followed by one `refund record: field=value` line each for invoice, amount, reason and date. `--out` writes the journal through `weregild.store.save_refund_journal` and appends `refund journal: PATH`; a failed write leaves no file and prints a `refund error:` line on stderr with exit `1`. `--show` reloads the `--out` file through `weregild.store.load_refund_journal` and appends `refund journal record: field=value` lines for the first record (invoice, amount, reason, date), or `refund journal records: 0` when empty; `--show` without `--out` is refused. A non-positive amount, an amount above paid, a paid amount above gross, a blank or over-200-byte reason, a non-calendar date and an unparseable amount print a `refund error:` line on stderr and exit `1` (`WER-36`). |
| `weregild journal --path PATH` | Read-only: loads the refund journal at `--path` through `weregild.store.load_refund_journal` (EUR) and prints one `journal settle: invoice=… gross=… paid=… outstanding=…` line per settlement, the `journal unapplied: …` total, one `journal record: invoice=… amount=… reason=… date=…` line per refund record and the `journal records: N` count. Nothing is written. A blank `--path`, a missing or unreadable file, a corrupt document or a journal stored in another currency print a `journal error:` line on stderr and exit `1` (`WER-36`). |
| `weregild settlement --journal PATH [--out PATH]` | Reads a settled journal file with `weregild.store.load_settled_journal` (EUR) and prints the settlement statement of `weregild.billing.settlement_statement_text`: `SETTLEMENT STATEMENT`, `Currency: EUR`, one `NUMBER gross=… paid=… outstanding=… fee=…` line per settlement (the recorded `FeeRecord` fee, `0.00` when the settlement has none), `Totals: gross=… paid=… outstanding=… fees=…` and `Unapplied: …`. With `--out` the text is written there atomically and `wrote settlement statement to PATH` is printed instead. A missing or unreadable journal, a journal the loader refuses (corrupt, foreign currency) and a failed `--out` write print a `settlement error:` line on stderr and exit `1`; a missing `--journal` is the aorte usage error (exit `2`). The text is printed verbatim (no escaping), so the CLI echoes only what the journal holds (`WER-38`, `WER-34`). |
| `weregild statement --csv PATH --as-of YYYY-MM-DD --customer NAME [--out PATH] [--json]` | Reads the same `invoice,due_date,gross,paid` ageing CSV, builds one settlement per row (gross, paid, outstanding = gross - paid) and the ageing report as of `--as-of`, then renders a customer statement through `weregild.billing.statement_doc`: with `--out` it writes the multi-page PDF (`render_statement`) atomically and prints `wrote statement PDF to PATH`; without `--out` it prints the plain text (`statement_text`: `STATEMENT`, `Customer:`, `As of:`, `Currency:`, one `NUMBER gross=… paid=… outstanding=…` row per settlement, one `label: AMOUNT (count)` row per bucket, `Total outstanding: …`, `Unreconciled: …`), or with `--json` the single-line wire JSON of `encode_statement` (round-tripping through `decode_statement`) instead. `--out` takes precedence over `--json`: when both are given only the PDF is written and the confirmation is printed. A missing or unreadable `--csv`, a malformed row, a non-calendar due date or `--as-of`, a malformed/negative/over-paid amount and a blank or over-long customer name print a `statement error:` line on stderr, print nothing on stdout and exit `1` (`WER-34`, `WER-40`). |
| `weregild aging --csv PATH --as-of YYYY-MM-DD [--json]` | Reads an `invoice,due_date,gross,paid` CSV (an optional exact header line and blank lines are skipped), ages the rows through `weregild.aging` and prints one `aging: bucket=LABEL count=N outstanding=AMOUNT` line per bucket followed by `aging: total=AMOUNT`; `--json` prints `weregild.wire.encode_aging_report` instead. An empty or header-only CSV yields five zero buckets. A missing or unreadable `--csv`, a malformed row, a non-calendar due date, a malformed/negative/over-paid amount or a non-calendar `--as-of` print an `aging error:` line on stderr and exit `1` (`WER-40`). |

Exit status: `0` on success; `1` on any `tax`/`fx` input error, a `refund error:`, a `journal error:`, or on `std.sys.IoError`
(for example an unwritable `--out` path); `2` for aorte usage/parse failures (no argument,
unknown subcommand/flag, missing flag value; measured by `tools/cli_adversarial.sh`).
Diagnostics echoing caller arguments (`net`, `amount`, `country`, `category`, `from`,
`to`, `out`) replace control characters (< 0x20, 0x7F) with `?` and truncate to 64
characters plus `...`. Supported `fx` codes are the 14 currencies in the bundled table;
supported `tax` countries are the 27 EU member-state codes.

Example:

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood build weregild.cli.main -o /tmp/weregild
/tmp/weregild version
/tmp/weregild tax 100.00 FR standard
/tmp/weregild fx 100.00 EUR USD
/tmp/weregild invoice --out /tmp/invoice.pdf --number INV-2026-001 --total 172.80
```

---

## weregild.gates

Four gates in package `weregild.gates` (`caps: [.Fs, .Env, .Stdio, .Process]`), all
token-level (no regex; comments and string literals are skipped) and read-only:

1. **G0 no-float scanner** (`main.blood`): forbids binary-float identifiers in library source.
2. **INV-id gate** (`invmap.blood`): every `test "..."` must cite a `WER-xx` invariant in its
   title, the contiguous standalone comment block above it, or the first contiguous comment
   block in its body.
3. **API-coverage gate** (`api_coverage.blood`): every `pub fn` in package `weregild` must be
   mapped to at least one `WER-xx` id in the declared table; selected by `--api-coverage`.
4. **Trap-audit gate** (`trap_audit.blood`): every `index`, `div`, `fallback`, `assert` and
   narrowing `cast` site in non-test `weregild` source must be covered by an allowlist entry
   (`proof/trap_allowlist.txt`, keyed by `file:symbol:kind`); selected by `--trap-audit`
   (optional `--allowlist PATH`). Unreviewed sites or stale allowlist rows exit non-zero.

```blood
pub const FLOATING_TOKENS: [str; 6] = ["f32", "f64", "to_f32", "to_f64", "from_f32", "from_f64"]

pub fn scan(src: str) -> Vec<str>
pub fn main() fails { std.sys.IoError, std.Malformed }
```

```blood
@derive(Copy, Eq)
pub enum TokKind { Ident, Number, Str, Comment, Punct }

pub struct Tok {
    pub kind: TokKind,
    pub text: str,
    pub line: u64,
    pub standalone: bool
}

pub struct TestInfo {
    pub title: str,
    pub line: u64,
    pub invs: Vec<str>
}

pub fn tokenize(src: str) -> Vec<Tok>
pub fn scan_tests(src: str) -> Vec<TestInfo>
pub fn run_inv_map(roots: Vec<str>, markdown: bool) -> u8 needs { std.sys.Fs, std.sys.Stdio } fails { std.sys.IoError, std.Malformed }
```

```blood
pub struct ApiEntry { pub symbol: str, pub invs: Vec<str> }
pub struct ApiTable { pub entries: Vec<ApiEntry>, pub errors: Vec<str> }
pub struct ApiReport {
    pub public_total: u64,
    pub covered: u64,
    pub mapped_entries: u64,
    pub uncovered: Vec<str>,
    pub stale: Vec<str>,
    pub empty_invs: Vec<str>,
    pub duplicates: Vec<str>,
    pub errors: Vec<str>
}

pub const API_TABLE: [str; 220]

pub fn is_inv_id(token: str) -> bool
pub fn scan_public_fns(src: str) -> Vec<str>
pub fn parse_api_table(rows: [str]) -> ApiTable
pub fn check_api_coverage(table: [str], public_fns: [str]) -> ApiReport
pub fn run_api_coverage(roots: Vec<str>, table: [str]) -> u8 needs { std.sys.Fs, std.sys.Stdio } fails { std.sys.IoError, std.Malformed }
```

| Item | Description |
|---|---|
| `scan(src)` | Returns every forbidden floating-point identifier occurrence in `src`, in source order. |
| `main()` | Without flags: scans every `.blood` file under each argument root (default root `weregild`; a `.blood` argument is treated as a file). Prints one `G0 no-float violation: <token> in <file>` line per hit; exits `1` via `std.sys.Process.exit` if any hit, otherwise prints `G0 no-float: OK (<n> files scanned)`. With `--inv-map`: treats remaining arguments as roots (default `weregild`), runs `run_inv_map`, supports `--map` to emit the markdown table (`# weregild INV map`, one row per test with `MISSING` for gaps, ending `Tests scanned: <n>; missing INV-id: <m>`). Missing ids exit `1`; otherwise prints `INV-id gate: OK (<n> tests scanned)`. With `--api-coverage`: runs `run_api_coverage` over the remaining roots and prints the API coverage summary. With `--trap-audit`: runs `run_trap_audit` over the remaining roots (default `weregild`, default allowlist `proof/trap_allowlist.txt`) and prints `trap audit gate: OK (<total> sites, <allowlisted> allowlisted, 0 unreviewed, 0 stale)` or lists unreviewed/stale rows and exits `1`. |
| `tokenize(src)` | Lexes Blood source enough to find tests, comments, strings and identifiers. |
| `scan_tests(src)` | Returns every `test "..."` declaration with its title, line and attached `WER-xx` ids (near-miss tokens such as `WER-1x` are rejected; duplicate ids are collapsed). |
| `run_inv_map(roots, markdown)` | Runs the gate over the roots (files or directories, recursively), printing `INV-id missing: <file>: <title> (line <n>)` per gap or the markdown map; returns `0` when all tests cite an id and `1` otherwise. |
| `is_inv_id(token)` | True for a `WER-<digits>` invariant token (digits only after the prefix). |
| `scan_public_fns(src)` | Returns every public function declared in `src`, in source order; a companion declaration `pub fn Type.method` yields `"Type.method"`. |
| `parse_api_table(rows)` | Parses `symbol|WER-xx[,WER-yy...]` rows into `ApiEntry` values and collects malformed-row errors. |
| `check_api_coverage(table, public_fns)` | Checks the table against the scanned public functions and reports uncovered, stale, duplicate and empty mappings (`ApiReport`). |
| `run_api_coverage(roots, table)` | Scans non-test `.blood` files under the roots, runs the check, prints diagnostics and `API coverage gate: OK (n/n public functions mapped, ...)` or `FAIL (...)`; returns `0`/`1`. |
| `API_TABLE` | The declared mapping for the 228 public functions of package `weregild`; see `proof/API_COVERAGE.md`. |

Trap-audit types and functions (`trap_audit.blood`):

```blood
pub const TRAP_CAST_TOKENS: [str; 5] = ["to_u8", "to_u32", "to_i32", "to_u64", "to_i64"]
pub const TRAP_KINDS: [str; 5] = ["index", "div", "fallback", "assert", "cast"]
pub const TRAP_KEYWORDS: [str; 37]

pub struct TrapSite { pub file: str, pub line: u64, pub kind: str, pub symbol: str }
pub struct AllowEntry { pub file: str, pub symbol: str, pub kind: str }
pub struct AllowTable { pub entries: Vec<AllowEntry>, pub errors: Vec<str> }
pub struct TrapReport {
    pub total: u64, pub allowlisted: u64,
    pub unreviewed: Vec<TrapSite>, pub stale: Vec<AllowEntry>,
    pub errors: Vec<str>
}

pub fn is_trap_cast(name: str) -> bool
pub fn is_trap_keyword(name: str) -> bool
pub fn is_trap_kind(name: str) -> bool
pub fn scan_trap_sites(file: str, src: str) -> Vec<TrapSite>
pub fn parse_trap_allowlist(text: str) -> AllowTable
pub fn audit_trap_sites(sites: Vec<TrapSite>, move table: AllowTable) -> TrapReport
pub fn run_trap_audit(roots: Vec<str>, allowlist_path: str) -> u8 needs { std.sys.Fs, std.sys.Stdio } fails { std.sys.IoError, std.Malformed }
```

Run the gates from the repo root:

```sh
blood run weregild.gates.main -- weregild
blood run weregild.gates.main -- --inv-map --map \
  weregild weregild.model weregild.pdf weregild.cli weregild.billing \
  weregild.store weregild.fuzz weregild.bench weregild.gates
blood run weregild.gates.main -- --api-coverage weregild
# API coverage gate: OK (190/190 public functions mapped, 190 entries, 0 uncovered, 0 stale)
blood run weregild.gates.main -- --trap-audit
# trap audit gate: OK (79 sites, 79 allowlisted, 0 unreviewed, 0 stale)
```

---

## weregild.fuzz

Coag campaign edge (`caps: [.Clock, .Env, .Fs, .Scheduler, .Stdio]`) implementing eight
`coag.campaign.Target` types over weregild invariants. See [FUZZING.md](FUZZING.md).

```blood
@derive(Copy) pub struct MoneyParseTarget {}
@derive(Copy) pub struct MoneyAddTarget {}
@derive(Copy) pub struct AllocateTarget {}
@derive(Copy) pub struct TaxTarget {}
@derive(Copy) pub struct WireRoundTripTarget {}
@derive(Copy) pub struct InvoiceTotalsTarget {}
@derive(Copy) pub struct MoneyWireTarget {}
@derive(Copy) pub struct PdfTarget {}

pub fn main() -> u8 needs { std.sys.Env, std.sys.Fs, std.sys.Clock, std.sys.Stdio }
```

| Item | Description |
|---|---|
| `MoneyParseTarget` (`wer-08-parse`) | WER-08/WER-06: an accepted parse re-parses to the same value; declared parse failures are accepted outcomes. |
| `MoneyAddTarget` (`wer-06-add-sub`) | WER-09/WER-06: `(a + b) - b == a` and `(a - b) + b == a`. |
| `AllocateTarget` (`wer-07-allocate`) | WER-07: allocation shares sum to the total and are non-negative. |
| `TaxTarget` (`wer-11-tax`) | WER-11: `breakdown.gross == net + tax`, `breakdown.tax == tax_on(net)`, net preserved. |
| `WireRoundTripTarget` (`wer-15-wire`) | WER-15: `decode_invoice(encode_invoice(inv))` re-encodes to the identical canonical JSON. |
| `InvoiceTotalsTarget` (`wer-01-invoice-totals`) | WER-01/WER-19: `totals` equals the sum of line net/tax/gross and `subtotal + tax == total` across EUR/JPY/KWD. |
| `MoneyWireTarget` (`wer-15-money-wire`) | WER-15: `encode_money` / `decode_money` round-trip is exact and re-encodes identically for EUR/JPY/KWD. |
| `PdfTarget` (`wer-16-pdf`) | WER-16: rendered invoice starts with `%PDF-1.7`, ends with `%%EOF`, contains `xref`, is byte-deterministic and reports `Page 1 of <expected_pages>`. |
| `main` | Arguments `seed execs_per_target workers work_dir out_json`, defaults `20261228 512 2 /tmp/wg-fuzz-work /tmp/wg-fuzz-evidence.json`. Runs one campaign per target, prints and writes summary JSON (`schema: "weregild-fuzz/1"`). Returns `0` on success, `1` after an error message to stderr. |

Each target calls `coag.campaign.Coverage.fail` with a `verify.FailureId` in suite
`weregild.fuzz` when an invariant is violated, otherwise returns `Coverage.hit(edges)`.

---

## weregild.model

Executable integer reference model for the money semantics (`caps: []`; used by T2
differentials in `weregild.model/model_tests.blood`). It emulates a signed 128-bit integer
from two `u64` limbs without any decimal rounding path; `decimal.Rounding` is only the mode
selector.

```blood
pub const weregild.model.VERSION: str = "0.1.1"

@derive(Copy)
pub struct U128 { pub hi: u64, pub lo: u64 }

@derive(Copy)
pub struct I128 { pub mag: U128, pub neg: bool }
```

### Unsigned/signed 128-bit helpers

| Signature | Description |
|---|---|
| `pub fn u128_from_u64(x: u64) -> U128` | Widening construction. |
| `pub fn u128_is_zero(a: U128) -> bool` | Zero test. |
| `pub fn u128_cmp(a: U128, b: U128) -> Ordering` | `Less`/`Equal`/`Greater`. |
| `pub fn u128_ge(a: U128, b: U128) -> bool` | `a >= b`. |
| `pub fn u128_add(a: U128, b: U128) -> U128 fails { std.Overflow }` | Checked 128-bit addition. |
| `pub fn u128_sub(a: U128, b: U128) -> U128` | Subtraction (caller guarantees `a >= b`). |
| `pub fn u128_lt_i64_max(a: U128) -> bool` | True when `a <= i64::MAX`. |
| `pub fn u128_mul(a: U128, b: U128) -> U128 fails { std.Overflow }` | Checked 128-bit multiplication. |
| `pub fn u128_mul_u64(a: U128, b: u64) -> U128 fails { std.Overflow }` | Checked multiply by a `u64`. |
| `pub fn u128_pow10(n: u8) -> U128 fails { std.Overflow }` | `10^n` checked. |
| `pub fn u128_divmod(a: U128, b: U128) -> (U128, U128) fails { std.DivByZero }` | Quotient and remainder; zero divisor fails `std.DivByZero`. |
| `pub fn u128_to_i64(a: U128, neg: bool) -> i64 fails { std.Overflow }` | Convert a signed magnitude to `i64`. |
| `pub fn i128_from_i64(x: i64) -> I128` | Signed construction from `i64`. |
| `pub fn i128_from_mag(mag: U128, neg: bool) -> I128` | Signed construction from magnitude and sign. |
| `pub fn i128_mul_i64(a: I128, b: i64) -> I128 fails { std.Overflow }` | Checked signed multiply by `i64`. |
| `pub fn i128_mul_u128(a: I128, b: U128) -> I128 fails { std.Overflow }` | Checked signed multiply by an unsigned magnitude. |

### Reference semantics (integer minor units)

All of these fail `{ std.Overflow, std.DivByZero }` unless noted (zero divisor is the
`DivByZero` source; arithmetic outside the supported range is `Overflow`):

| Signature | Description |
|---|---|
| `pub fn ref_div_round(num: I128, den: I128, rounding: decimal.Rounding) -> i64 fails { std.Overflow, std.DivByZero }` | Integer division of signed values with the named rounding mode. |
| `pub fn ref_mul_div_round(a: i64, b: i64, d: i64, rounding: decimal.Rounding) -> i64 fails { std.Overflow, std.DivByZero }` | `round(a * b / d)` with one rounding. |
| `pub fn ref_tax_on(net_minor: i64, bps: u32, rounding: decimal.Rounding) -> i64 fails { ... }` | VAT on a net minor amount. |
| `pub fn ref_tax_from_gross(gross_minor: i64, bps: u32, rounding: decimal.Rounding) -> i64 fails { ... }` | VAT inside a gross minor amount. |
| `pub fn ref_prorate(amount_minor: i64, kept: i64, total: i64, rounding: decimal.Rounding) -> i64 fails { ... }` | Proration reference. |
| `pub fn ref_money_mul(amount_minor: i64, qty_mantissa: i64, qty_scale: u8, rounding: decimal.Rounding) -> i64 fails { ... }` | `Money.mul` reference. |
| `pub fn ref_money_div(amount_minor: i64, divisor_mantissa: i64, divisor_scale: u8, rounding: decimal.Rounding) -> i64 fails { ... }` | `Money.div` reference. |
| `pub fn ref_line_net(unit_price_minor: i64, qty_mantissa: i64, qty_scale: u8) -> i64 fails { ... }` | Line net with HalfEven. |
| `pub fn ref_line_tax(net_minor: i64, bps: u32) -> i64 fails { ... }` | Line tax with HalfEven. |
| `pub fn ref_allocate(total_minor: i64, weights: [u64]) -> Vec<i64> fails { std.Malformed, std.Overflow, std.DivByZero }` | Largest-remainder allocation. |
| `pub fn parse_rate(text: str) -> (u64, u8) fails { std.Malformed }` | Parses an exact `per_eur` rate literal as `(mantissa, scale)`. |
| `pub fn ref_fx_convert(amount_minor: i64, from_per_eur: str, to_per_eur: str, from_minor_digits: u8, to_minor_digits: u8, rounding: decimal.Rounding) -> i64 fails { std.Malformed, std.Overflow, std.DivByZero }` | Cross-rate through EUR. |
| `pub fn ref_money_add(a: i64, b: i64) -> i64 fails { std.Overflow }` | Checked integer addition. |
| `pub fn ref_rate_graduated(prices: [i64], caps: [i64], qty: i64) -> Vec<i64>` | Graduated tier rating. |
| `pub fn ref_rate_volume(prices: [i64], caps: [i64], qty: i64) -> Vec<i64>` | Volume tier rating. |
| `pub fn ref_sum_lines(lines: [i64]) -> i64` | Sum of line amounts. |
| `pub fn ref_window_sum(quantities: [i64], ats: [u64], from: u64, to: u64) -> i64` | Half-open window sum. |
| `pub fn ref_cycle_days(start_day: i64, end_day: i64) -> i64` | Cycle length. |
| `pub fn ref_cycle_overlap(a_start: i64, a_end: i64, b_start: i64, b_end: i64) -> i64` | Cycle overlap. |
| `pub fn ref_cycle_contains(start_day: i64, end_day: i64, day: i64) -> bool` | Membership in a half-open cycle. |
| `pub fn ref_status_transition(status: u8, command: u8) -> u8` | Abstract status/command transition table. |

---

## Typical flow

Invoice with VAT -> issue/pay through the idempotent book -> append to the audit chain ->
render the PDF. (The CLI step is the shell command shown after the snippet; the CLI's
`invoice` subcommand renders a built-in sample document rather than calling this function.)

```blood
fn invoice_flow() -> str fails {
    decimal.InvalidScale,
    decimal.Inexact,
    std.Overflow,
    std.Malformed,
    weregild.vat.NoSuchRate,
    weregild.invoice.InvoiceError,
} {
    // 1. VAT: compile-time rate for the destination member state, one exact breakdown.
    let net = weregild.money.Money.parse("120.00", move weregild.currency.EUR {})?
    let taxed = weregild.tax.apply(net, .FR, .Standard, .DomesticTaxable, .HalfEven)?

    // 2. Invoice: Draft -> add line -> issue -> pay, each through the idempotent book.
    let line = weregild.invoice.LineItem.new("Consulting", decimal.Decimal.ONE, taxed.net, taxed.rate.bps)
    let draft = weregild.invoice.Invoice.new("INV-2026-001", move weregild.currency.EUR {})
    let with_line = draft.add_line(line)?
    let book = weregild.invoice.InvoiceBook.new(with_line)
    let issued = book.apply(
        weregild.invoice.IdempotencyKey.from("issue-INV-2026-001"),
        weregild.invoice.InvoiceCommand.Issue,
    )?
    let paid = book.apply(
        weregild.invoice.IdempotencyKey.from("pay-INV-2026-001"),
        weregild.invoice.InvoiceCommand.Pay,
    )?
    let invoice = paid.invoice()
    let totals = issued.invoice().totals()?

    // 3. Audit: append the facts and verify the hash chain.
    let log = weregild.AuditLog.new()
    let _ = log.append("issued INV-2026-001 total ${weregild.money.Money.format(totals.total)}")
    let _ = log.append("paid INV-2026-001")
    assert log.verify()

    // 4. PDF: render the invoice document as PDF 1.7 bytes.
    let doc = weregild.pdf.InvoiceDoc {
        number: invoice.number.clone(),
        seller: "Weregild Seller Ltd",
        buyer: "Example Buyer SA",
        currency: "EUR",
        lines: ["Consulting services 120.00"],
        subtotal: weregild.money.Money.format(totals.subtotal),
        tax: weregild.money.Money.format(totals.tax),
        total: weregild.money.Money.format(totals.total),
    }
    let pdf_bytes = weregild.pdf.render_invoice(doc)
    let audit_hex = log.digest_hex()
    let _ = pdf_bytes
    "paid ${invoice.number} ${weregild.money.Money.format(totals.total)} audit=${audit_hex}"
}

// 5. CLI: the edge that prints, converts and writes PDFs
//    weregild tax 100.00 FR standard
//    weregild fx 100.00 EUR USD
//    weregild invoice --out invoice.pdf --number INV-2026-001 --total 172.80
```

Expected intermediate values for the example above (EUR 120.00 at FR standard 20%):
`Taxed.net = EUR 120.00`, `Taxed.tax = EUR 24.00`, `Taxed.gross = EUR 144.00`,
`Invoice.totals() = { subtotal EUR 120.00, tax EUR 24.00, total EUR 144.00 }`, and
`log.len() == 2`, `log.verify() == true`.

Equivalent structured flow (wire round-trip and billing run):

```blood
let json = weregild.wire.encode_invoice(issued.invoice())      // canonical wire JSON
let back = weregild.wire.decode_invoice(json, move weregild.currency.EUR {})?
let result = weregild.billing.run(mut book, request, key)?    // totals + audit + PDF
let stored = weregild.store.save_invoice("/tmp/invoice.wg", result.outcome.invoice())?
```

The exact type of `request` (`BillingRequest<C>`), `key` (`IdempotencyKey`) and the fallible
error rows are shown in the `weregild.billing` and `weregild.store` sections above.
