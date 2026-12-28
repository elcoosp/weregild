# weregild — security review and threat model

Scope: `weregild 0.1.0` (R0–R6) on Blood `0.0.25`, reviewed at source level on 2026-12-28.
`weregild` is a **billing and invoicing library**, not a payment service provider: it computes
and records money, invoice state, usage, tax, FX, audit hashes and PDF bytes. It has no
network, no storage, no authentication, no card processing and no key management. Security of
the deployed system therefore rests on the embedding application around it.

This document records the threat model, what was reviewed, the mitigations that exist in the
code, and the residual risks the integrator must own.

## Assets and trust boundaries

Assets whose integrity matters:

- **monetary amounts** — `Money<C>`, line/invoice totals, tax, FX conversions, proration,
  usage charges;
- **invoice state and numbering** — lifecycle transitions and the sequential number series;
- **idempotency records** — the journal that prevents double-issue/double-pay;
- **usage events and rated totals** — the billing basis;
- **the audit chain** — tamper evidence over recorded payloads;
- **rendered PDF documents** — valid, non-injectable output;
- **the caller's machine** when running the CLI — files written via `invoice --out`.

Trust boundaries:

- **Caller code is trusted.** The library package is pure (`caps: []`, no `needs`, no I/O). It
  cannot authenticate callers, persist state, enforce access control, or observe failures of
  the surrounding process. The embedding application is responsible for authentication,
  authorisation, transport security, storage, key management and concurrency control.
- **Inputs are untrusted.** Amount strings (`Money.parse`), locale tags (`format_money`), usage
  events (`id`, `metric`, `quantity`, `at`), invoice text fields passed to the PDF writer, and
  CLI arguments may be attacker-controlled.
- **An adversary** can craft arbitrary input strings, decimals, ids and argv; can observe and
  modify serialised ledger/invoice/audit data outside the process; cannot modify compiled
  code; cannot break SHA-256.

Out of scope: card data / PCI, payment capture, user identity, TLS, multi-tenancy, database
storage, tax advice, legal retention rules, and any secret handling.

## What was reviewed

Read end to end and checked against their tests/claims:

- library sources: `weregild/currency.blood`, `money.blood`, `vat.blood`, `tax.blood`,
  `invoice.blood`, `subscription.blood`, `proration.blood`, `usage.blood`, `fx.blood`,
  `format.blood`, `audit.blood`, `weregild.blood`;
- edges: `weregild.pdf/write.blood` (PDF 1.7 writer), `weregild.cli/main.blood` (aorte CLI),
  `weregild.gates/main.blood` (G0 no-float scanner);
- manifests and dependency pins: `weregild/package.blood`, `weregild.pdf/package.blood`,
  `weregild.gates/package.blood`, `weregild.cli/package.blood`, `workspace.blood`,
  `package.lock`;
- tests and claims: `weregild/*_tests.blood`, `weregild.pdf/pdf_tests.blood`,
  `weregild.gates/scanner_tests.blood`, `CLAIMS.md`, `docs/STATUS.md`, `docs/phases/R0..R6`;
- verified in this review: `blood --db /tmp/wg-H7-db check weregild`, `lint`, `test weregild`,
  `run weregild.gates.main -- weregild` (results in "Verification" below).

Not audited: the internals of third-party dependencies (`decimal`, `merkle`, `pdf`, `glotte`,
`aorte`); only their manifests, pins and used API surface were inspected. See "Dependency
trust".

## Mitigations in code

### 1. Money precision and no binary float

- Every amount is `decimal.Decimal` at the currency's minor-unit scale (`EUR` 2, `JPY` 0,
  `KWD` 3). No `f32`/`f64` appears in the library. The G0 gate
  (`weregild.gates.main`, token scanner, no regex) refuses `f32`, `f64`, `to_f32`, `to_f64`,
  `from_f32`, `from_f64` identifiers in source; it skips `//` comments, `"..."` strings and
  raw `r#"..."#` strings.
- `Money<C>` keeps the currency in the type parameter, and its fields (`amount`, `cur`) are
  private, so an amount of one currency cannot be combined with another at compile time and
  cannot be constructed without a constructor that establishes the minor-unit scale.
- `Money.parse` uses exact rescaling (`rescale_exact`): extra fraction digits fail
  `decimal.Inexact` rather than being silently rounded. Rounding only happens where the caller
  passes an explicit `decimal.Rounding` (`from_decimal`, `from_major`, `mul`, `div`,
  `allocate`).
- `Money.mul`/`div` use `mul_rounded`/`div_rounded` to round once directly into minor units,
  avoiding double rounding. `Money.allocate` is largest-remainder and its shares sum exactly
  to the input.
- Overflow is checked: `checked_add`/`checked_sub`/`checked_mul` in `decimal`, and
  `Money.minor` rejects values above `i64::MAX` or with a non-zero high word. Failures are
  `std.Overflow`, never wrapping or saturation.
- The unreachable-error fallbacks (`?? decimal.Decimal.ZERO` in `Money.zero` and the VAT
  helpers) only guard constant transformations that cannot fail (`scale <= 4`, `i64` zero).

### 2. Currency mixing

- Type-level currency separation as above. The only cross-currency path is `weregild.fx`,
  which is explicit (`to_target`, `to_eur`, `eur_to`), requires the caller's rounding mode,
  and labels the rate table with a date.
- `FxTable.lookup` is case-sensitive and returns `None` for absent codes; `to_target` fails
  `std.Malformed` for an unknown source or target. The CLI restricts currency codes to the 14
  table entries.
- `Money.exact_eq` compares the currency code and exact decimal value; all other arithmetic
  is within one type `C`.

### 3. VAT rules and tax arithmetic

- The EU-27 table is compile-time data with integer basis points; no runtime parsing and no
  float. A category with no rate in a member state (e.g. Denmark reduced) resolves to `None`
  and `weregild.tax.apply` fails `weregild.vat.NoSuchRate` instead of charging 0%.
- Reverse charge, export zero-rating and exemption charge zero tax by design and carry the
  treatment tag in `Taxed` for downstream reporting.
- `tax_on` multiplies by `bps / 10000` with one rounding; `tax_from_gross` divides by
  `10000 + bps >= 10000` (the impossible `DivByZero` arm is mapped to `std.Overflow`).
  `gross == net + tax` holds by construction and in the tests.

### 4. Invoice lifecycle and idempotency

- Typed state machine (`InvoiceStatus`, `InvoiceError`): every illegal edge is refused and
  every transition returns a new value, leaving the prior invoice intact. `issue` requires at
  least one line and a non-empty number.
- `InvoiceBook.apply` scans the journal by exact key value before doing anything: a known key
  returns `Replayed` with the recorded invoice and changes no state, journal entry or number
  sequence, so replay cannot double-apply, even if the caller sends a different command under
  that key. A command refused by the state machine records no key (the same key can be retried
  after the book is fixed).
- `InvoiceBook.next_number` produces `PREFIX-000001`, `PREFIX-000002`, ... from a `u64`
  counter that advances by exactly one per call in a single book (no gaps in one process).

### 5. Usage ingestion and rating

- `UsageEvent.validate` / `UsageEvent.new` refuse empty `id`, empty `metric` and
  non-positive quantities with the typed `UsageError` before anything is stored.
- `UsageLedger.ingest` is idempotent by exact event id: same payload (id, metric, timestamp,
  decimal-equal quantity) -> `Duplicate`; different payload -> `Conflict`; malformed events
  fail and are never stored. Order is deterministic (insertion order).
- Windowed totals and charges use a half-open `[from, to)` (charges: `[0, at_period_end)`),
  exact decimal sums (`Decimal.sum` checks overflow).
- Each tier slice is `Money.mul(unit_price, slice, rounding)`, so every tier rounds once into
  minor units; totals are the sum of those lines. A plan with an empty tier table fails
  `std.Malformed` instead of indexing an empty vector.

### 6. FX conversions

- Bundled ECB-style table as compile-time decimal strings; unknown codes fail `std.Malformed`.
- One rounding into the target's minor unit: `amount * to.per_eur / from.per_eur` with
  `div_rounded` and `Money.from_decimal`. `EUR -> EUR` is exact.
- `FxRate.eur_per_unit` fails `std.DivByZero` if a zero rate is ever supplied (the bundled
  rates are all positive).

### 7. Locale formatting

- `format.format_money` parses the locale tag via glotte; any glotte parse failure
  (`Malformed`, `TooLong`, `UnsupportedCalendar`) falls back to `format_money_fallback` /
  `Money.format`, so a bad tag cannot fail the caller. Formatting options are constructed
  programmatically (no format-string interpolation of untrusted data).
- Money values never lose their exact minor-unit digits; KWD uses `max_fraction: 4` with
  `min_fraction: 3` to work around a glotte 0.2.1 quirk, and `Money` guarantees scale 3.

### 8. Audit tamper evidence

- Hashes go through `pkg/merkle`'s public API (`HashAlg.Sha256.hash_leaf` / `hash_node`); no
  `std.crypto` in the library.
- Each entry hash commits to `seq`, the previous entry's hash (zero digest at genesis) and
  `hash_leaf(payload)`; the chain is recomputed from genesis by `verify_chain` /
  `AuditLog.verify`, which checks `seq == index`, `prev`, `payload_hash` and `hash`. Tests
  cover flipped payload, flipped seq, flipped entry hash and a dropped middle entry.
- `root`, `tree_head`, `proof` and `verify_inclusion` expose a Merkle tree over entry hashes
  so a single entry can be proven against a committed head; `verify_inclusion` turns every
  merkle error into `false`. `digest_hex` is deterministic 64-character lowercase hex.

### 9. PDF injection

- The PDF writer builds fixed object syntax itself; caller text only ever appears inside PDF
  literal strings in a content stream as `(...) Tj`. `escape_pdf_text` backslash-escapes
  `\`, `(`, `)` and the control bytes newline, carriage return and tab, so text cannot close
  the literal string, inject content-stream operators or break the one-operator-per-line
  layout.
- Content stream length, xref offsets and object numbers are computed from exact byte
  lengths; positions and font sizes are integers (no float). Output is deterministic for
  identical inputs.
- The write path does not call `pkg/pdf`; that package is used only by the tests to parse,
  validate and extract text from the generated bytes.

### 10. CLI input handling

- `aorte` parses a typed `Command` enum; flags and subcommands are not ad-hoc string
  splitting. The library stays `caps: []`; capabilities (`.Env, .Fs, .Process, .Stdio, .Tty`)
  are declared only in `weregild.cli` (and `.Fs, .Env, .Stdio, .Process` in the gate).
- `tax` parses the amount as exact EUR `Money.parse`, accepts only the 27 fixed EU country
  codes and 6 fixed category names, and resolves the rate from the compile-time table.
  `fx` accepts only the 14 fixed currency codes and normalises through EUR. Bad input
  produces a plain `tax error:` / `fx error:` message and exit status `1`; no shell, no
  network, no dynamic code.
- `invoice --out PATH` writes the rendered PDF bytes to a caller-supplied path through
  `std.sys.Fs.write`; `--number` and `--total` are plain text fields in the sample document.

### 11. Dependency trust and pins

- `package.lock` pins every dependency to a Git ref, a 40-hex commit and a BLAKE3 content
  hash:
  - `decimal`, `merkle`, `pdf`, `config`, `toml`, `verify` from `anomalyco/blood` tag
    `v0.0.25` (commit `427981f4d5a53da52eaa1f70b75170bd23c2de46`), Blood std packages;
  - `glotte` (`elcoosp/glotte` tag `v0.3.0`, commit `15a8905e...`) with `glotte.data`;
  - `aorte` (`elcoosp/aorte` tag `v0.1.1`, commit `0bf98f17...`), with `config` and `verify`.
- Capability grants are minimal: library deps are `caps: []`; `aorte` has
  `[.Env, .Fs, .Stdio, .Tty]`; `workspace.blood` grants `aorte -> config` only `.Env, .Fs`.
- No runtime network or FFI; the library and PDF writer are pure.

## Residual risks and limitations

| Risk | Current state | What the integrator must do |
|---|---|---|
| **No signing keys yet** | The audit chain is an unkeyed SHA-256 hash chain. `charnel` (signing keys) is unpublished, so no signature/MAC/timestamp is attached to entries or roots. Anyone who can rewrite the stored log can recompute a valid chain. | Persist the log and anchor the head/root (`AuditLog.head`, `tree_head`, `digest_hex`) in a separate trusted store (e.g. periodic publication or an append-only external witness). Treat the chain as tamper-*evident* only against partial edits, not proof of authorship. Add signatures when charnel lands. |
| **Pre-alpha crypto dependency** | `pkg/merkle` (and Blood crypto generally) is pre-alpha and unaudited. The chain relies on its SHA-256 `hash_leaf`/`hash_node` and Merkle inclusion proofs. | Do not treat the audit trail as a production-grade cryptographic commitment until merkle is audited; keep the design swappable. |
| **In-memory only, no storage/DB** | `AuditLog`, `InvoiceBook`, `UsageLedger` live in process memory; there is no persistence, transaction or crash recovery. Idempotency keys are remembered only inside the live `InvoiceBook`; a restart forgets them. | Own persistence and durability: serialise journal keys, invoice state, events and the audit log yourself, restore them on boot, and make the write + key record atomic in your store. |
| **No concurrency control** | Mutable values (`mut InvoiceBook`, `mut UsageLedger`, `mut AuditLog`) are not synchronised; nothing prevents two processes from using the same book or number series. | Serialise access per book/log/ledger (single writer or your own locking); allocate number series from one owner. |
| **Idempotency scope** | Replay detection is per book and by exact key string; a key reused with a different command returns the recorded invoice rather than raising a misuse error. Keys have no expiry and no cryptographic binding to request content. | Use one key per logical request, never reuse keys, bound journal growth in your storage layer, and validate that a replay's returned invoice is the one the caller expects. |
| **Not a PSP / no auth** | No payment capture, card data, caller authentication, authorisation, TLS or multi-tenant isolation. | Keep those responsibilities in the surrounding service; never expose the CLI or library directly to untrusted users without your own controls. |
| **Static tax and FX data** | VAT table is a December 2026 snapshot (one reduced rate per member state; second reduced rates not represented) and FX rates are fixed compile-time literals labelled `2026-12-24`; `FxTable.from_date` can relabel the same rates with any date. | Treat rates as of the snapshot date; refresh them and your legal/tax review before real billing. Record the table date you actually used. |
| **Custom currencies** | Built-in markers have minor units 0–3. A custom `Currency` with `minor_units > 4` would not format correctly through glotte (fraction cap), and any custom type is trusted caller code. | Define custom currency markers carefully; prefer the 27 built-in markers. |
| **Numeric limits** | `decimal.Decimal` scale is bounded at 28; `Money.minor` is `i64`; arithmetic fails `std.Overflow` rather than saturating. Quantities with more than 28 significant scale digits are refused. | Validate magnitudes and precision at your boundary; handle `std.Overflow`/`decimal.InvalidScale` as rejected input, never retry blindly. |
| **Usage ledger growth / DoS** | `UsageLedger.ingest` scans the ledger linearly and `total`/`total_between` scan all events; ids, metrics and payload sizes are unbounded strings, and there are no rate limits. | Bound event size and count, rate-limit ingestion, and partition ledgers per tenant/period before real traffic. |
| **PDF output limits** | Escaping prevents literal-string breakout, but the writer has no encryption, no digital signature, no PDF/A, no page overflow handling (long lines or many lines overlap/clip) and writes raw UTF-8 bytes into Helvetica literal strings (no WinAnsi/Unicode font encoding; built-in Type1 Helvetica only renders Latin-1 glyphs). | Do not rely on PDFs as signed/authenticated documents; authenticate via the audit trail/your service. Keep names/lines short and ASCII-safe for rendering. |
| **CLI file writes** | `invoice --out PATH` writes to any path the user can write, with no sanitisation; `tax`/`fx` input errors print a diagnostic and exit 1. | Run the CLI as a trusted local tool with trusted arguments; for automation prefer the library and check the error variants. |
| **Third-party code not audited** | `glotte`, `aorte` and the Blood `decimal`/`merkle`/`pdf` packages were reviewed only at manifest and API-use level. Git tags are mutable; the lockfile commit + hash is the actual pin. | Keep `package.lock` committed and verify hashes on update; review upstream changes before bumping. Do not add network, FFI or crypto deps to the library package. |
| **No secret material** | The library stores no secrets; hashes are of payloads that may themselves be sensitive (invoice data). | Avoid putting secrets in audit payloads; payloads are not encrypted. |
| **Audit payload canonicalisation** | Payloads are opaque `str`; the chain does not define a canonical serialisation. | Serialise payloads deterministically before appending, so independent verifiers hash the same bytes. |

## Verification

Commands run from the repository root with the isolated lane store:

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood --db /tmp/wg-H7-db check weregild
blood --db /tmp/wg-H7-db lint
blood --db /tmp/wg-H7-db test weregild
blood --db /tmp/wg-H7-db run weregild.gates.main -- weregild
```

Observed at the end of this review (with concurrent lane work in the same checkout):

- `check weregild`: `ok: check`;
- `lint`: exit 0, with warnings only in files being edited/added by other lanes;
- `test weregild`: `ok listed=0 picked=227 executed=227 passed=227 failed=0 skipped=0
  refused=0` (includes property/fuzz tests added in the WAVE 2 hardening lanes; the R0–R6
  baseline in `docs/STATUS.md` is 119 tests);
- `run weregild.gates.main -- weregild`: `G0 no-float: OK (28 files scanned)`.

The G0 scan and the per-mitigation tests named in `CLAIMS.md` are the evidence for the claims
above. Lane H7 adds these three documents only and no tests or code.

## Summary

At this stage weregild is safe to use as an **in-process calculation and record-keeping
engine with trusted callers**: money is exact and typed, illegal invoice transitions and
malformed usage events are refused, tax and FX failures are explicit rather than silently
zero, the audit chain detects partial edits, and PDF text is escaped. It is **not yet a
production security boundary on its own**: there is no storage, no key-backed signing, no
concurrency control, no authentication, and the Merkle dependency is pre-alpha. Those gaps are
integration responsibilities and are listed above so they are not mistaken for library
guarantees.
