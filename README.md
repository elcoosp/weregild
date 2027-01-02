<div align="center">
  <img src="https://cdn.jsdelivr.net/gh/elcoosp/weregild@main/docs/logo.png" alt="weregild Logo" width="300"/>
  <p>
    <strong>Proof-first billing and invoicing for Blood: exact minor-unit money, EU VAT, proration, usage rating and PDF invoices, with 41 machine-checked invariants.</strong><br/>
    weregild is a Blood library that keeps every amount a whole number of cents in a typed currency and
    never lets a float near a price. It covers the path from a priced line item to an issued, paid,
    idempotent invoice with an audit chain and a PDF. Every public function maps to a registered
    invariant, proven with z3 SMT, checked against an integer reference model and fuzzed.
  </p>
  <p>
    <a href="https://github.com/elcoosp/weregild/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/elcoosp/weregild/ci.yml?style=flat-square&label=ci" alt="CI status"/></a>
    <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/version-0.1.1-blue?style=flat-square" alt="Version 0.1.1"/></a>
    <a href="LICENSE-MIT"><img src="https://img.shields.io/badge/license-MIT%20OR%20Apache--2.0-blue?style=flat-square" alt="License: MIT OR Apache-2.0"/></a>
    <a href="workspace.blood"><img src="https://img.shields.io/badge/blood-0.0.30-B3122E?style=flat-square" alt="Blood toolchain 0.0.30"/></a>
    <a href="docs/STATUS.md"><img src="https://img.shields.io/badge/tests-945%20passing-brightgreen?style=flat-square" alt="Tests passing"/></a>
    <a href="CLAIMS.md"><img src="https://img.shields.io/badge/unsafe-0-brightgreen?style=flat-square" alt="Zero unsafe"/></a>
    <a href="inv.toml"><img src="https://img.shields.io/badge/proof-41%20invariants-B3122E?style=flat-square" alt="33 proven invariants"/></a>
  </p>
  <p>
    <a href="#quickstart">Quickstart</a> •
    <a href="#what-you-get">What you get</a> •
    <a href="#how-it-works">How it works</a> •
    <a href="#proof-first">Proof-first</a> •
    <a href="docs/">Docs</a>
  </p>
</div>

## Quickstart

Prerequisite: Blood 0.0.30 on your `PATH`.

```bash
curl -fsSL https://blood-lang.org/install.sh | sh -s -- --version 0.0.30
export PATH="$HOME/.blood/bin:$PATH"
git clone https://github.com/elcoosp/weregild && cd weregild

blood build weregild.cli.main -o /tmp/weregild
/tmp/weregild tax 100.00 FR standard
/tmp/weregild fx 100.00 EUR USD
```

```text
tax: net=EUR 100.00 rate=20.00% tax=EUR 20.00 gross=EUR 120.00 country=FR category=standard
fx: 100.00 EUR -> USD 108.23
```

The end-to-end example runs money, VAT, invoice lifecycle, idempotency, proration, usage
tiers, FX, audit chain, billing PDF and store round trip in one program:

```bash
blood build weregild.examples.quickstart.main -o /tmp/wg-example
/tmp/wg-example /tmp/wg-example.pdf
```

```text
weregild quickstart
money: EUR 100.00 + EUR 25.00 = EUR 125.00
vat: FR standard 20.00% net=EUR 100.00 tax=EUR 20.00 gross=EUR 120.00
invoice: INV-2026-001 lines=2 subtotal=EUR 400.00 tax=EUR 80.00 total=EUR 480.00
lifecycle: issue=APPLIED status=Issued pay=APPLIED status=Paid
replay: pay=REPLAYED applied_keys=2 status=Paid
proration: 10/30 of EUR 300.00 = EUR 100.00
usage: api_calls quantity=25.00 tiers=2 [EUR 1.00,EUR 0.75] charge=EUR 1.75 ingest=Accepted/Duplicate/Accepted
fx: EUR 480.00 -> USD 519.50
audit: entries=2 verified=true digest=93a19dacdb7229dd1968553a0d3a5489228b86f931e2f038b3ea36ab861fdb27
billing: INV-2026-002 applied=true lines=2 subtotal=EUR 201.75 tax=EUR 40.35 total=EUR 242.10
pdf: wrote /tmp/weregild-example.pdf bytes=1395
store: reloaded INV-2026-002 status=Issued lines=2 total=EUR 242.10
done
```

## What you get

- **Exact money, typed by currency** — `Money<C>` wraps `decimal.Decimal` at the currency's
  minor-unit scale (`EUR` 2, `JPY` 0, `KWD` 3). Mixing currencies is a compile error, and
  `Money.parse` refuses sub-minor digits instead of rounding.
- **EU VAT arithmetic** — compile-time EU-27 rate table, categories, OSS destination rules,
  `tax_on`, `tax_from_gross` and a net/tax/gross `breakdown`, rounded once per line.
- **Invoice lifecycle with idempotency** — Draft → Issued → Paid/Void as a checked state
  machine, a gap-free number sequence, and an `InvoiceBook` whose replay of a recorded key
  returns the same invoice without mutating anything.
- **Credit notes and refunds** — a credit note reverses all or part of an issued invoice
  with the same single-rounding lines, and a `CreditLedger` numbers notes sequentially,
  replays a recorded idempotency key and refuses a cumulative over-credit past the invoice
  gross.
- **E-invoice export and import** — a UBL 2.1 / EN 16931 invoice and credit-note XML writer
  over the invoice arithmetic, with every field XML-escaped and byte-deterministic output,
  and a reader (`parse_ubl`, `parse_ubl_credit_note`) that round-trips it and refuses, with
  a declared `UblError`, any document outside the mapped subset.
- **Subscriptions and metered usage** — half-open cycles, exact day proration, mid-cycle plan
  changes, idempotent event ingestion (duplicate vs conflict) and graduated/volume tiers.
- **Audit chain, wire codecs and durable store** — SHA-256 hash chain with Merkle roots and
  an external anchor, validated JSON codecs, atomic file persistence (invoices, invoice
  books, credit ledgers, usage events, audit and anchor).
- **PDF invoices and credit notes** — a from-scratch PDF 1.7 writer with byte-accurate
  xref, escaping and deterministic output; `render_credit_note` prints the credited
  invoice number on the document.
- **Proof, not just tests** — 41 registered invariants, 41 z3 SMT files (275 checks), an
  integer reference model as differential oracle, 9 coag fuzz targets and four gate
  binaries.

## How it works

One pure library package (`weregild/`, `caps: []`) holds money, VAT, tax, invoice, credit
notes, e-invoice XML, subscription, proration, usage, FX, audit and wire. Thin workspace members wrap it:
`weregild.pdf` (PDF writer), `weregild.billing` (invoice + audit + PDF run), `weregild.store`
(atomic files), `weregild.cli` (aorte commands), `weregild.gates` (gate scanners),
`weregild.model` (reference model), `weregild.fuzz` (coag campaign target) and `weregild.bench`.

```mermaid
flowchart LR
  L["Line items"] --> M["Money&lt;C&gt; exact decimal"]
  M --> V["VAT / tax single rounding"]
  V --> I["Invoice totals"]
  I --> B["InvoiceBook: idempotent apply + numbering"]
  B --> A["Audit chain (SHA-256)"]
  B --> P["PDF invoice"]
  B --> W["Wire JSON"]
  B --> S["Atomic store"]
```

## Usage

```blood
// from examples/quickstart.blood
let net: weregild.money.Money<weregild.currency.EUR> = eur("100.00")?
let rate: weregild.vat.VatRate = match weregild.vat.rule_for(.FR, .Standard) {
    .Some(r) => r,
    .None => fail std.Malformed { at: 0u64 },
}
let bd: weregild.tax.TaxBreakdown<weregild.currency.EUR> = weregild.tax.breakdown(net, rate, .HalfEven)?
// bd.tax   == EUR 20.00
// bd.gross == EUR 120.00
```

CLI commands (`weregild.cli`):

| Command | What it does |
|---|---|
| `weregild version` | Print the CLI version |
| `weregild tax <net> <country> <category>` | Resolve an EU VAT rate and print net, rate, tax, gross |
| `weregild fx <amount> <from> <to>` | Convert between currencies using the reference table |
| `weregild invoice --out <path> [--number N] [--total T]` | Render a sample invoice PDF |
| `weregild einvoice [--out P] [--number N] [--net A] [--seller ...] [--buyer ...] [--date D]` | Render a sample invoice as UBL 2.1 XML |
| `weregild einvoice-import --file P [--json] [--out P] [--save P]` | Read a UBL 2.1 invoice or credit note: summary line, the wire JSON with `--json`, or a `weregild.store` invoice file with `--save` |
| `weregild store-save-invoice --ubl P --out P` | Save a UBL 2.1 invoice document into a `weregild.store` invoice file |
| `weregild store-show-invoice --file P [--json] [--out P]` | Print a stored invoice's summary line, or its wire JSON with `--json` |
| `weregild store-save-credit-note --ubl P --out P` | Save a UBL 2.1 credit note document into a `weregild.store` note file |
| `weregild store-show-credit-note --file P [--json] [--out P]` | Print a stored credit note's summary line, or its wire JSON with `--json` |
| `weregild store-import-invoice --ubl P --book P` | Adopt a UBL 2.1 invoice as the current invoice of a `weregild.store` book file |
| `weregild audit-verify --file P` | Verify a store audit chain against its payloads: entry count, payload count and head hash |
| `weregild audit-append --file P --payload T` | Append a payload to a store audit chain file and print the new chain head |
| `weregild store-show-book --file P [--json] [--out P]` | Read a store book file and print its summary (current invoice, sequence, applied keys, totals) or wire JSON; `--out` writes the view to a file |
| `weregild usage-rate --events P [--metric M] [--tiers S] [--mode graduated\|volume] [--from T] [--to T]` | Rate wire usage events against an increasing `up_to:price` tier table: accepted/duplicate counts, quantity, per-tier lines and charge |
| `weregild usage-invoice --events P [--metric M] [--tiers S] [--mode graduated\|volume] [--number N] [--customer C] [--from T] [--to T] [--out P]` | Rate wire usage events and issue one invoice for the rated charge, optionally saved as a store invoice file |
| `weregild export-ubl --file P [--seller S --seller-vat V --seller-country C] [--buyer B --buyer-vat V --buyer-country C] [--date D] [--out P]` | Export a store invoice file as a UBL 2.1 e-invoice XML document |
| `weregild export-ubl-credit-note --file P [--seller S --seller-vat V --seller-country C] [--buyer B --buyer-vat V --buyer-country C] [--date D] [--out P]` | Export a store credit note file as a UBL 2.1 credit note XML document |
| `weregild credit [--out P] [--pdf P] [--invoice INV] [--number CN] [--amount A] [--gross G]` | Credit part of an invoice, print the balance, optionally write the ledger JSON and the credit note PDF |

See [docs/API.md](docs/API.md) for the full public API and [docs/EXAMPLES.md](docs/EXAMPLES.md)
for walkthroughs.

## Proof-first

Every public function maps to at least one invariant in [inv.toml](inv.toml), and every test
cites its invariant id. The tiers:

| Tier | Meaning | Here |
|---|---|---|
| T0 | construction / compiler theorem | `Money<C>` scale invariant, currency separation |
| T2 | bounded exhaustive / FSM model-check | trap audit, lifecycle FSM |
| T3 | algebraic / kernel lemma | 33 invariants; `proof/smt/` carries 41 z3 files (275 checks) |
| T4 | justified residue | glotte locale data (external table) |

```bash
export PATH="$HOME/.blood/bin:$PATH"
blood check && blood lint && blood test
blood run weregild.gates.main -- weregild                       # G0 no-float scan
blood run weregild.gates.main -- --api-coverage weregild       # API-invariant coverage
blood run weregild.gates.main -- --trap-audit                   # trap allowlist
blood run weregild.gates.main -- --doc-counts                   # quoted counts vs the tree
blood run weregild.gates.main -- --inv-map weregild weregild.model weregild.pdf \
  weregild.cli weregild.billing weregild.store weregild.fuzz weregild.bench weregild.gates
sh proof/smt/run.sh                                             # 41 files / 275 checks unsat
```

## Status

> [!NOTE]
> Release `0.1.1` (2027-01-01): the library is pre-1.0, so a `0.MINOR.0` bump may still
> carry a breaking API change.

- Toolchain: Blood 0.0.30 (`workspace.blood`), macOS arm64 in CI.
- Tests: 945 passing, 0 failing; API coverage 228/228; trap audit 295/295 allowlisted; G0 no-float 74 files; SMT
  41 files / 275 checks unsat; benchmarks 51 rows with `slo.toml` budgets.
- Honest limits are listed in [docs/LIMITS.md](docs/LIMITS.md); the ones that matter most:
  the audit anchor is a keyed digest, not a signature; the allocation conservation proof
  covers n = 2..9, not an arbitrary share count; VAT and FX are compile-time snapshots
  (FX is replaceable with `FxTable.custom`); there is no auth, tenancy, TLS, database or
  server — a library plus a stateless CLI over single-writer files; the PDF uses a built-in
  Type1 Latin-1 font and is neither PDF/A nor signed.

## Learn more

- [docs/API.md](docs/API.md) — public API and invariants
- [docs/CONTRACTS.md](docs/CONTRACTS.md) — contract clauses
- [docs/STATUS.md](docs/STATUS.md) — gate results and registry
- [docs/SECURITY.md](docs/SECURITY.md) — trust boundary and reviews
- [docs/PERF.md](docs/PERF.md) — benchmark baseline and budgets
- [docs/SMT_PROOFS.md](docs/SMT_PROOFS.md) — z3 proof catalogue
- [ARCHITECTURE.md](ARCHITECTURE.md) — design contract
- [SPEC.md](SPEC.md) — frozen semantics
