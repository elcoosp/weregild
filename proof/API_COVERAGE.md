# weregild — API-invariant coverage (LANE Q2, refreshed LANE T2, WAVE 11; refreshed LANE D3, WAVE 21, 2026-12-28)

Doctrine: every public API must have at least one invariant from `inv.toml`.
Scope: the public functions of package `weregild` (13 library modules with `pub fn`,
163 `pub fn` declarations). `weregild/currency.blood` exports zero-sized marker types and
the `Currency` trait (no `pub fn`); facade constant `weregild.VERSION` is not a function.

WAVE 21 refresh: the table now maps all 163 public functions, including `Money.write` (allocation-free canonical writer added in the competitor-brief wave) and the 13 added since
the WAVE 16 snapshot (`InvoiceBook.rebind`, `JournalRecord.*`, `InvoiceBook.journal`,
`InvoiceBook.from_parts`, `encode_book`, `decode_book`, and the four `weregild.anchor`
functions `anchor_from_log`, `Anchor.verify`, `Anchor.matches`, `Anchor.inspect`). The
anchor rows map to WER-05 in the gate table; the dedicated registry entry WER-28 exists
for the anchor soundness statement (see the cross-check below).

## Gate command

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood --db /tmp/wg-D3-db run weregild.gates.main -- --api-coverage weregild
# API coverage gate: OK (163/163 public functions mapped, 163 entries, 0 uncovered, 0 stale)
```

The gate is implemented in `weregild.gates/api_coverage.blood` and selected by
`--api-coverage` in `weregild.gates/main.blood`. It scans library sources with the existing
token lexer (no regex): it finds every `pub fn` declaration, including `Type.method`
companions, skips `*_tests.blood`, parses the `symbol|WER-xx[,WER-yy...]` table
(`API_TABLE`), and fails (exit 1) on any of: public function not in the table (uncovered),
table symbol that is not a public function (stale), a row with no or a malformed INV-id,
duplicate rows, or a malformed row. `covered` counts public functions with at least one
INV-id.

## Uncovered count before/after

| State | Public functions | Mapped to >= 1 INV-id | Uncovered |
|---|---:|---:|---:|
| Before the gate (no API-coverage gate or mapping) | 149 | 0 verified | 149 unmapped |
| WAVE 16 refresh (`--api-coverage weregild`) | 158 | 158 | 0 |
| WAVE 21 current tree (`--api-coverage weregild`) | 162 | 162 | 0 |
| competitor-brief wave (`--api-coverage weregild`) | 163 | 163 | 0 |

`Uncovered` table (symbols genuinely without an invariant): **empty (0 rows)**. Every public
function is served by at least one existing invariant, so no new INV-id is proposed for the
API table; accessors inherit the invariant of the representation they expose (e.g.
`Money.amount` -> WER-18 scale; `AuditLog.entry` -> WER-05 chain; anchor functions ->
WER-05/WER-28; key/outcome accessors -> WER-02 idempotency).

## Full mapping (163 symbols)

### weregild.money (31)

| Public symbol | INV-id(s) |
|---|---|
| `Money.zero` | WER-03,WER-18 |
| `Money.from_minor` | WER-03,WER-18 |
| `Money.from_major` | WER-03,WER-06,WER-18 |
| `Money.from_decimal` | WER-06,WER-09,WER-18 |
| `Money.parse` | WER-06,WER-08,WER-18 |
| `Money.amount` | WER-18 |
| `Money.minor_units` | WER-03,WER-18 |
| `Money.currency_code` | WER-03,WER-18 |
| `Money.symbol` | WER-03,WER-18 |
| `Money.minor` | WER-09,WER-18 |
| `Money.add` | WER-01,WER-06,WER-09,WER-18,WER-20,WER-27 |
| `Money.sub` | WER-06,WER-09,WER-18,WER-20 |
| `Money.neg` | WER-06,WER-18 |
| `Money.abs` | WER-06,WER-18 |
| `Money.scale_by` | WER-06,WER-09,WER-18 |
| `Money.mul` | WER-06,WER-09,WER-18,WER-20 |
| `Money.div` | WER-06,WER-09,WER-17,WER-18 |
| `Money.allocate` | WER-07,WER-17,WER-18 |
| `Money.sum` | WER-01,WER-06,WER-09,WER-18 |
| `Money.cmp` | WER-03,WER-18,WER-20 |
| `Money.lt` | WER-18,WER-20 |
| `Money.le` | WER-18,WER-20 |
| `Money.gt` | WER-18,WER-20 |
| `Money.ge` | WER-18,WER-20 |
| `Money.min` | WER-18,WER-20 |
| `Money.max` | WER-18,WER-20 |
| `Money.is_zero` | WER-18 |
| `Money.is_negative` | WER-18 |
| `Money.is_positive` | WER-18 |
| `Money.exact_eq` | WER-18 |
| `Money.format` | WER-21 |
| `Money.write` | WER-18,WER-21 |

### weregild.vat (13)

| Public symbol | INV-id(s) |
|---|---|
| `VatRate.from_bps` | WER-11 |
| `VatRate.bps` | WER-11 |
| `VatRate.decimal` | WER-11 |
| `VatRate.text` | WER-11 |
| `code_of` | WER-11 |
| `name_of` | WER-11 |
| `row_valid` | WER-11 |
| `table_valid` | WER-11 |
| `eu27_table` | WER-11 |
| `row_for` | WER-11 |
| `rule_for` | WER-11 |
| `oss_rule_for` | WER-11 |
| `effective_rate` | WER-11 |

### weregild.tax (4)

| Public symbol | INV-id(s) |
|---|---|
| `tax_on` | WER-06,WER-11,WER-18,WER-20 |
| `tax_from_gross` | WER-06,WER-11,WER-18 |
| `breakdown` | WER-06,WER-11,WER-18 |
| `apply` | WER-06,WER-11,WER-17 |

### weregild.invoice (37)

| Public symbol | INV-id(s) |
|---|---|
| `LineItem.new` | WER-01,WER-18 |
| `LineItem.net` | WER-01,WER-06,WER-18 |
| `LineItem.tax` | WER-01,WER-06,WER-11,WER-18 |
| `LineItem.gross` | WER-01,WER-06,WER-18 |
| `Invoice.new` | WER-04 |
| `Invoice.line_count` | WER-01,WER-04 |
| `Invoice.add_line` | WER-01,WER-04 |
| `Invoice.issue` | WER-04 |
| `Invoice.pay` | WER-04 |
| `Invoice.void` | WER-04 |
| `Invoice.totals` | WER-01,WER-06,WER-18 |
| `IdempotencyKey.from` | WER-02 |
| `IdempotencyKey.value` | WER-02 |
| `IdempotencyKey.is_empty` | WER-02 |
| `IdempotencyKey.matches` | WER-02 |
| `OneShotKey.from` | WER-02 |
| `OneShotKey.into_key` | WER-02 |
| `OneShotKey.value` | WER-02 |
| `Outcome.invoice` | WER-02 |
| `Outcome.key` | WER-02 |
| `Outcome.is_applied` | WER-02 |
| `Outcome.is_replayed` | WER-02 |
| `InvoiceBook.new` | WER-02,WER-22 |
| `InvoiceBook.current` | WER-02 |
| `InvoiceBook.sequence` | WER-22 |
| `InvoiceBook.applied_count` | WER-02 |
| `InvoiceBook.next_number` | WER-22 |
| `InvoiceBook.apply` | WER-02,WER-04,WER-22 |
| `InvoiceBook.apply_once` | WER-02 |
| `InvoiceBook.rebind` | WER-02,WER-19 |
| `JournalRecord.new` | WER-02,WER-15 |
| `JournalRecord.key_text` | WER-02 |
| `JournalRecord.key` | WER-02 |
| `JournalRecord.invoice` | WER-02 |
| `JournalRecord.status` | WER-02 |
| `InvoiceBook.journal` | WER-02 |
| `InvoiceBook.from_parts` | WER-02 |

### weregild.typed_invoice (10)

| Public symbol | INV-id(s) |
|---|---|
| `TypedInvoice.new` | WER-04 |
| `TypedInvoice.add_line` | WER-04 |
| `TypedInvoice.issue` | WER-04 |
| `TypedInvoice.pay` | WER-04 |
| `TypedInvoice.void` | WER-04 |
| `TypedInvoice.invoice` | WER-04 |
| `TypedInvoice.number` | WER-04 |
| `TypedInvoice.runtime_status` | WER-04 |
| `TypedInvoice.line_count` | WER-04 |
| `TypedInvoice.totals` | WER-01,WER-04 |

### weregild.subscription (9)

| Public symbol | INV-id(s) |
|---|---|
| `Cycle.new` | WER-17,WER-24 |
| `Cycle.days` | WER-17,WER-24 |
| `Cycle.overlap` | WER-17,WER-24 |
| `Cycle.contains` | WER-24 |
| `Plan.new` | WER-17,WER-24 |
| `Subscription.new` | WER-24 |
| `Subscription.trial` | WER-24 |
| `activate` | WER-24 |
| `cancel` | WER-24 |

### weregild.proration (3)

| Public symbol | INV-id(s) |
|---|---|
| `prorate` | WER-06,WER-09,WER-12,WER-17,WER-18 |
| `change_plan` | WER-06,WER-09,WER-12,WER-17 |
| `cancel_at` | WER-06,WER-09,WER-12,WER-17 |

### weregild.usage (12)

| Public symbol | INV-id(s) |
|---|---|
| `UsageEvent.new` | WER-13,WER-17 |
| `UsageEvent.validate` | WER-13,WER-17 |
| `UsageLedger.new` | WER-13 |
| `UsageLedger.len` | WER-13 |
| `UsageLedger.ids` | WER-13 |
| `UsageLedger.ingest` | WER-13 |
| `UsageLedger.total` | WER-23 |
| `UsageLedger.total_between` | WER-23 |
| `rate` | WER-06,WER-17,WER-23 |
| `charge` | WER-06,WER-23 |
| `charge_total` | WER-06,WER-23 |
| `UsageLedger.rollup` | WER-06,WER-23 |

### weregild.fx (8)

| Public symbol | INV-id(s) |
|---|---|
| `FxTable.reference` | WER-14 |
| `FxTable.from_date` | WER-14 |
| `FxTable.date` | WER-14 |
| `FxTable.lookup` | WER-14 |
| `FxRate.eur_per_unit` | WER-14,WER-17 |
| `to_target` | WER-06,WER-09,WER-14,WER-17,WER-18 |
| `to_eur` | WER-06,WER-09,WER-14,WER-17,WER-18 |
| `eur_to` | WER-06,WER-09,WER-14,WER-17,WER-18 |

### weregild.format (2)

| Public symbol | INV-id(s) |
|---|---|
| `format_money` | WER-21 |
| `format_money_fallback` | WER-21 |

### weregild.audit (15)

| Public symbol | INV-id(s) |
|---|---|
| `AuditLog.new` | WER-05 |
| `AuditLog.append` | WER-05 |
| `AuditLog.len` | WER-05 |
| `AuditLog.entry` | WER-05 |
| `AuditLog.payload` | WER-05 |
| `AuditLog.entries` | WER-05 |
| `AuditLog.payloads` | WER-05 |
| `AuditLog.head` | WER-05 |
| `verify_chain` | WER-05 |
| `AuditLog.verify` | WER-05 |
| `AuditLog.root` | WER-05 |
| `AuditLog.tree_head` | WER-05 |
| `AuditLog.proof` | WER-05 |
| `AuditLog.verify_inclusion` | WER-05 |
| `AuditLog.digest_hex` | WER-05 |

### weregild.anchor (4)

| Public symbol | INV-id(s) |
|---|---|
| `anchor_from_log` | WER-05 |
| `Anchor.verify` | WER-05 |
| `Anchor.matches` | WER-05 |
| `Anchor.inspect` | WER-05 |

### weregild.wire (14)

| Public symbol | INV-id(s) |
|---|---|
| `encode_book` | WER-02,WER-15 |
| `decode_book` | WER-02,WER-15 |
| `encode_money` | WER-15 |
| `decode_money` | WER-06,WER-15 |
| `encode_line_item` | WER-15 |
| `decode_line_item` | WER-15 |
| `encode_totals` | WER-15 |
| `decode_totals` | WER-15 |
| `encode_invoice` | WER-15 |
| `decode_invoice` | WER-15 |
| `encode_usage_event` | WER-15 |
| `decode_usage_event` | WER-13,WER-15,WER-17 |
| `encode_audit_entry` | WER-05,WER-15 |
| `decode_audit_entry` | WER-05,WER-15 |

## Registry cross-check

- Every mapped INV-id exists in `inv.toml`: 23 distinct ids referenced, missing: 0.
- Not referenced by package `weregild` functions: WER-10, WER-16, WER-25, WER-26, WER-28.
  WER-10 is the library-wide no-float gate; WER-16, WER-26 cover the separate
  `weregild.pdf` and `weregild.store` packages; WER-25 covers the INV-id/API-coverage gate
  self-tests; WER-28 is the anchor soundness entry in `inv.toml`, whose four anchor-function
  rows in `API_TABLE` currently cite WER-05 (not a coverage gap; a citation to update).
- No binary float and no regex heuristics were introduced by this lane.

## Verification (measured, WAVE 21)

```text
blood --db /tmp/wg-D3-db run weregild.gates.main -- --api-coverage weregild
  -> API coverage gate: OK (163/163 public functions mapped, 163 entries, 0 uncovered, 0 stale)
blood --db /tmp/wg-D3-db run weregild.gates.main -- weregild
  -> G0 no-float: OK (54 files scanned)
blood --db /tmp/wg-D3-db run weregild.gates.main -- --inv-map \
  weregild weregild.model weregild.pdf weregild.cli weregild.billing \
  weregild.store weregild.fuzz weregild.bench weregild.gates
  -> INV-id gate: OK (678 tests scanned)
```

Gate self-tests live in `weregild.gates/api_coverage_tests.blood` and cite WER-25 (gate
self-consistency) because no dedicated invariant exists for the API-coverage gate.

