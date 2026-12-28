# weregild — public API reference

Source-derived reference for weregild `0.1.0` on Blood `0.0.25`. Everything listed here is
`pub` in the workspace; private helpers are omitted.

Conventions used below:

- `C`, `C1`, `C2` stand for a currency marker with the exact bound
  `C: weregild.currency.Currency + std.Copy` (the bound is spelled out in the source).
- Methods are written in their declaration form (`Money.add(a, b)`); Blood also lets the
  first parameter be written as a method call (`a.add(b)`).
- `fails { ... }` lists are flat and exact, as declared in the source. See
  [ERRORS.md](ERRORS.md) for what each error means and how to handle it.
- `weregild` (the library package) is pure: `caps: []`, no `needs`, no I/O. I/O lives only in
  the `weregild.cli` and `weregild.gates` edges.
- Amounts are `decimal.Decimal` based. Rounding is always an explicit
  `decimal.Rounding` variant: `.HalfEven`, `.HalfAwayFromZero`, `.HalfTowardZero`,
  `.TowardZero`, `.AwayFromZero`, `.Ceiling`, `.Floor`.

| Module (file) | Package | Namespace |
|---|---|---|
| `weregild.currency` (`weregild/currency.blood`) | `weregild` | `weregild.currency` |
| `weregild.money` (`weregild/money.blood`) | `weregild` | `weregild.money` |
| `weregild.vat` (`weregild/vat.blood`) | `weregild` | `weregild.vat` |
| `weregild.tax` (`weregild/tax.blood`) | `weregild` | `weregild.tax` |
| `weregild.invoice` (`weregild/invoice.blood`) | `weregild` | `weregild.invoice` |
| `weregild.subscription` (`weregild/subscription.blood`) | `weregild` | `weregild.subscription` |
| `weregild.proration` (`weregild/proration.blood`) | `weregild` | `weregild.proration` |
| `weregild.usage` (`weregild/usage.blood`) | `weregild` | `weregild.usage` |
| `weregild.fx` (`weregild/fx.blood`) | `weregild` | `weregild.fx` |
| `weregild.format` (`weregild/format.blood`) | `weregild` | `weregild.format` |
| `weregild.audit` (`weregild/audit.blood`) | `weregild` | `weregild` |
| `weregild.pdf` (`weregild.pdf/write.blood`) | `weregild.pdf` | `weregild.pdf` |
| `weregild.cli` (`weregild.cli/main.blood`) | `weregild.cli` | `weregild.cli` |
| `weregild.gates` (`weregild.gates/main.blood`) | `weregild.gates` | `weregild.gates` |

Facade: `weregild.VERSION: str = "0.1.0"`.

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

### Constructors

| Signature | Description |
|---|---|
| `pub fn Money.zero<C>(move cur: C) -> Money<C>` | Zero in currency `C`. |
| `pub fn Money.from_minor<C>(minor: i64, move cur: C) -> Money<C> fails { decimal.InvalidScale }` | Builds an amount from minor units (`from_minor(1234, EUR)` is EUR 12.34). |
| `pub fn Money.from_major<C>(major: i64, move cur: C) -> Money<C> fails { decimal.InvalidScale, std.Overflow }` | Builds an amount from whole major units (`from_major(12, EUR)` is EUR 12.00); rescales HalfEven. |
| `pub fn Money.from_decimal<C>(value: decimal.Decimal, move cur: C, rounding: decimal.Rounding) -> Money<C> fails { decimal.InvalidScale, std.Overflow }` | Quantizes an arbitrary decimal into the currency's minor units with the given rounding. |
| `pub fn Money.parse<C>(text: str, move cur: C) -> Money<C> fails { std.Malformed, std.Overflow, decimal.InvalidScale, decimal.Inexact }` | Parses a plain decimal string (`"12.34"`, `"-0.05"`); digits beyond the currency's minor unit are refused (`decimal.Inexact`), never rounded. |

### Accessors

| Signature | Description |
|---|---|
| `pub fn Money.amount<C>(m: Money<C>) -> decimal.Decimal` | Underlying exact decimal at the currency's minor-unit scale. |
| `pub fn Money.minor_units<C>(m: Money<C>) -> u8` | Number of minor-unit decimal places of the currency. |
| `pub fn Money.currency_code<C>(m: Money<C>) -> str` | ISO 4217 code of the currency. |
| `pub fn Money.symbol<C>(m: Money<C>) -> str` | Conventional symbol of the currency. |
| `pub fn Money.minor<C>(m: Money<C>) -> i64 fails { std.Overflow }` | The amount as a signed count of minor units (cents); fails `std.Overflow` when it does not fit in `i64`. |
| `pub fn Money.format<C>(m: Money<C>) -> str` | Canonical text form used in ledgers and PDFs: `"EUR 12.34"`. |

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

| Signature | Description |
|---|---|
| `pub fn tax_on<C>(net: weregild.money.Money<C>, rate: weregild.vat.VatRate, rounding: decimal.Rounding) -> weregild.money.Money<C> fails { decimal.InvalidScale, std.Overflow }` | VAT on a net amount: `net * bps / 10000`, exact, rounded once into minor units. |
| `pub fn tax_from_gross<C>(gross: weregild.money.Money<C>, rate: weregild.vat.VatRate, rounding: decimal.Rounding) -> weregild.money.Money<C> fails { decimal.InvalidScale, std.Overflow }` | VAT contained in a gross amount: `gross * bps / (10000 + bps)`, exact, rounded once. |
| `pub fn breakdown<C>(net: weregild.money.Money<C>, rate: weregild.vat.VatRate, rounding: decimal.Rounding) -> TaxBreakdown<C> fails { decimal.InvalidScale, std.Overflow }` | Splits a net amount into net, tax and gross (`gross = net + tax`). |
| `pub fn apply<C>(net: weregild.money.Money<C>, country: weregild.vat.EuCountry, category: weregild.vat.VatCategory, treatment: weregild.vat.VatTreatment, rounding: decimal.Rounding) -> Taxed<C> fails { decimal.InvalidScale, std.Overflow, weregild.vat.NoSuchRate }` | Applies a VAT treatment: reverse charge/export/exemption charge zero and keep the tag; domestic and intra-EU B2C use the member state rate. |

---

## weregild.invoice

Typed invoice lifecycle on top of `Money<C>`, with penny-exact totals, an idempotent
`InvoiceBook` and sequential numbering.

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
| `pub fn Invoice.add_line<C>(inv: Invoice<C>, item: LineItem<C>) -> Invoice<C> fails { InvoiceError }` | Appends a line; only legal while Draft. |
| `pub fn Invoice.issue<C>(inv: Invoice<C>) -> Invoice<C> fails { InvoiceError }` | `Draft -> Issued`; requires at least one line and a non-empty number. |
| `pub fn Invoice.pay<C>(inv: Invoice<C>) -> Invoice<C> fails { InvoiceError }` | `Issued -> Paid`; Draft fails `NotIssued`, Paid fails `AlreadyPaid`. |
| `pub fn Invoice.void<C>(inv: Invoice<C>) -> Invoice<C> fails { InvoiceError }` | `Draft | Issued -> Void`; a Paid invoice cannot be voided. |
| `pub fn Invoice.totals<C>(inv: Invoice<C>) -> Totals<C> fails { decimal.InvalidScale, std.Overflow }` | Sums line nets, line taxes and the grand total penny-exactly on demand (never cached). |

### Idempotency and the invoice book

```blood
@derive(Eq)
pub struct IdempotencyKey { raw: str }   // raw is private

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
| `pub fn Outcome.invoice(o: Outcome<C>) -> Invoice<C>` | The invoice carried by the outcome (owned copy). |
| `pub fn Outcome.key(o: Outcome<C>) -> IdempotencyKey` | The idempotency key carried by the outcome. |
| `pub fn Outcome.is_applied(o: Outcome<C>) -> bool` | True when the outcome is the fresh `Applied` case. |
| `pub fn Outcome.is_replayed(o: Outcome<C>) -> bool` | True when the outcome is the recorded `Replayed` case. |
| `pub fn InvoiceBook.new(move inv: Invoice<C>) -> InvoiceBook<C>` | Book whose current invoice is `inv`, empty key journal, counter at zero. |
| `pub fn InvoiceBook.current(book: InvoiceBook<C>) -> Invoice<C>` | The book's current invoice (a copy). |
| `pub fn InvoiceBook.sequence(book: InvoiceBook<C>) -> u64` | How many numbers the book has handed out. |
| `pub fn InvoiceBook.applied_count(book: InvoiceBook<C>) -> u64` | How many distinct keys the book has applied. |
| `pub fn InvoiceBook.next_number(mut book: InvoiceBook<C>, series_prefix: str) -> str` | Next sequential number `PREFIX-000001`, `PREFIX-000002`, ...; the counter advances by one per call. |
| `pub fn InvoiceBook.apply(mut book: InvoiceBook<C>, key: IdempotencyKey, command: InvoiceCommand) -> Outcome<C> fails { InvoiceError }` | Applies a lifecycle command under `key`; a known key returns `Replayed` without changing state, journal or sequence; a refused command records nothing. |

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
| `pub fn Cycle.days(c: Cycle) -> i64` | Length of the cycle in whole days. |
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

pub struct FxTable { date: str }   // date is private
```

The bundled table covers 14 codes (`EUR USD GBP CHF JPY SEK NOK DKK PLN CZK HUF RON BGN KWD`)
as exact decimal literals parsed at lookup time.

| Signature | Description |
|---|---|
| `pub fn FxTable.reference() -> FxTable` | The bundled ECB-style table labelled `REFERENCE_DATE`. |
| `pub fn FxTable.from_date(date: str) -> FxTable` | A table labelled with a caller-supplied date (same bundled rates). |
| `pub fn FxTable.date(table: FxTable) -> str` | Date label of this rate table. |
| `pub fn FxTable.lookup(table: FxTable, code: str) -> Option<FxRate>` | Looks up a currency by ISO 4217 code (case-sensitive); unknown codes return `None`. |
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

Both are infallible. Unknown or malformed tags never fail; they fall back to the canonical
format. Locale data (glotte) ships numeric data for en, fr, ar, ja and ru.

---

## weregild.audit

Hash-chained append-only audit trail over `pkg/merkle` SHA-256. Declared in file
`weregild/audit.blood` with namespace `weregild`, so the names are `weregild.AuditLog`, etc.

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

## weregild.pdf

From-scratch minimal PDF 1.7 writer in package `weregild.pdf` (pure, `caps: []`): one A4 page
with Helvetica text, byte-accurate xref table, trailer and `%%EOF`. No binary float.

```blood
pub struct InvoiceDoc {
    pub number: str
    pub seller: str
    pub buyer: str
    pub currency: str
    pub lines: Vec<str>
    pub subtotal: str
    pub tax: str
    pub total: str
}
```

| Signature | Description |
|---|---|
| `pub fn escape_pdf_text(text: str) -> str` | Escapes a PDF literal string: backslash, both parentheses, and the control bytes newline, carriage return and tab are backslash-escaped so each text operator stays on one content-stream line; other bytes (including UTF-8) pass through. |
| `pub fn bytes_to_str(bytes: [u8]) -> str fails { std.Malformed }` | Decodes PDF bytes back to text when they are valid UTF-8. |
| `pub fn text_page(lines: [str]) -> Vec<u8>` | Produces a valid one-page PDF 1.7 with one text line per entry of `lines`. |
| `pub fn render_invoice(invoice: InvoiceDoc) -> Vec<u8>` | Renders an `InvoiceDoc` as a valid one-page PDF 1.7 invoice. |

---

## weregild.cli

aorte command edge in package `weregild.cli`. Declares capabilities
`.Env, .Fs, .Process, .Stdio, .Tty`; the library it calls stays `caps: []`.

```blood
@derive(cli.Command)
@cli.Command(name: "weregild", about: "Billing and invoicing CLI", version: "0.1.0")
pub enum Command {
    Version,
    Tax { net: str, country: str, category: str },
    Fx { amount: str, from: str, to: str },
    Invoice { out: str, number: str, total: str },
}

pub fn main() -> u8 needs { std.sys.Env, std.sys.Stdio, std.sys.Fs }
```

| Subcommand | Behaviour |
|---|---|
| `weregild version` | Prints `weregild 0.1.0` (from `weregild.VERSION`). |
| `weregild tax <net> <country> <category>` | Parses `net` as EUR (exact `Money.parse`), resolves the country code (EU-27, `EL` for Greece) and category (`standard`, `reduced`, `super_reduced`, `parking`, `zero`, `exempt`), computes `tax.breakdown` with HalfEven and prints `tax: net=EUR ... rate=...% tax=EUR ... gross=EUR ... country=... category=...`. Unknown country/category, unparseable/too-precise/out-of-range amount, or a member state with no rate for the category prints a `tax error: ...` line and exits `1` (see [ERRORS.md](ERRORS.md)). |
| `weregild fx <amount> <from> <to>` | Converts through `FxTable.reference()` and EUR using HalfEven (`fx_to_eur` / `fx_from_eur`), prints `fx: <amount> <from> -> <formatted target>`. Unknown source/target currency, bad amount, zero rate or overflow prints an `fx error: ...` line and exits `1`. |
| `weregild invoice [--out PATH] [--number INV-2026-001] [--total 172.80]` | Renders a sample `InvoiceDoc` (seller `Weregild Seller Ltd`, buyer `Example Buyer SA`, EUR, two lines, subtotal `144.00`, tax `28.80`, total from `--total`) via `weregild.pdf.render_invoice`; writes the PDF to `--out` or emits the raw bytes on stdout when `--out` is omitted. |

Exit status: `0` on success; `1` on any `tax`/`fx` input error, on `std.sys.IoError`
(for example an unwritable `--out` path), and for aorte parse failures (reported through
`cli.report`). Supported `fx` codes are the 14 currencies in the bundled table; supported
`tax` countries are the 27 EU member-state codes.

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

G0 no-float gate binary in package `weregild.gates` (caps `.Fs, .Env, .Stdio, .Process`).
Token-based scanner over Blood source: comments and string literals are skipped, no regex.

```blood
pub const FLOATING_TOKENS: [str; 6] = ["f32", "f64", "to_f32", "to_f64", "from_f32", "from_f64"]

pub fn scan(src: str) -> Vec<str>
pub fn main() fails { std.sys.IoError, std.Malformed }
```

| Item | Description |
|---|---|
| `scan(src)` | Returns every forbidden floating-point identifier occurrence in `src`, in source order. |
| `main` | Scans every `.blood` file under each argument root (default root `weregild`; a `.blood` argument is treated as a file). Prints one `G0 no-float violation: <token> in <file>` line per hit; exits `1` via `std.sys.Process.exit` if any hit, otherwise prints `G0 no-float: OK (<n> files scanned)`. |

Run it from the repo root:

```sh
blood run weregild.gates.main -- weregild
```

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
