# weregild — security review and threat model

Scope: `weregild 0.1.0` (R0–W21) on Blood `0.0.25`, reviewed at source level on 2026-12-28.
`weregild` is a **billing and invoicing library**, not a payment service provider: it computes
and records money, invoice state, usage, tax, FX, audit hashes, wire JSON and PDF bytes, and
ships a durable store adapter plus fuzz/gate edges. The pure library has no network, no
storage, no authentication, no card processing and no key management; only the explicit edge
packages (`weregild.store`, `weregild.cli`, `weregild.gates`, `weregild.fuzz`) declare
capabilities. Security of the deployed system therefore rests on the embedding application
around it.

This document records the threat model, what was reviewed, the mitigations that exist in the
code, and the residual risks the integrator must own.

## Assets and trust boundaries

Assets whose integrity matters:

- **monetary amounts** — `Money<C>`, line/invoice totals, tax, FX conversions, proration,
  usage charges;
- **invoice state and numbering** — lifecycle transitions, the typed wrapper, and the
  sequential number series;
- **idempotency records** — the journal that prevents double-issue/double-pay;
- **usage events and rated totals** — the billing basis;
- **the audit chain** — tamper evidence over recorded payloads;
- **the external audit anchor** — a caller-held anchor (Merkle root, entry count, keyed
  digest) stored outside the log to detect rollback, extension and rewrite (WER-28);
- **wire documents** — canonical JSON exchanged between processes;
- **stored documents** — invoice, events and audit files written by `weregild.store`;
- **rendered PDF documents** — valid, non-injectable output;
- **the caller's machine** — files written by the CLI (`invoice --out`) and the store edge
  (`save_*`, `append_audit`) under the caller's `std.sys.Fs` grant.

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
  `invoice.blood`, `typed_invoice.blood`, `subscription.blood`, `proration.blood`,
  `usage.blood`, `fx.blood`, `format.blood`, `audit.blood`, `anchor.blood`, `wire.blood`,
  `weregild.blood`;
- edges: `weregild.pdf/write.blood` and `weregild.pdf/layout.blood` (PDF 1.7 writer and
  pagination), `weregild.cli/main.blood` (aorte CLI), `weregild.gates/main.blood` (G0
  no-float scanner and `--inv-map` entry), `weregild.gates/invmap.blood` (INV-id gate),
  `weregild.billing/billing.blood` (pure billing orchestrator),
  `weregild.store/store.blood` (durable file adapter, `caps: [.Fs, .Clock]`, including
  `save_anchor`/`load_anchor`),
  `weregild.fuzz/main.blood` (coag campaign targets, `caps: [.Clock, .Env, .Fs, .Scheduler,
  .Stdio]`);
- proof-first sources: `SPEC.md`, `inv.toml` (40 invariants, WER-01..WER-40), `PROOF_HOLES.md`,
  `weregild.model/model.blood` (executable reference model), `proof/*.json`,
  `docs/TRAP_AUDIT.md`, `docs/LEMMAS.md`;
- manifests and dependency pins: `weregild/package.blood`, `weregild.pdf/package.blood`,
  `weregild.billing/package.blood`, `weregild.store/package.blood`,
  `weregild.fuzz/package.blood`, `weregild.gates/package.blood`,
  `weregild.cli/package.blood`, `weregild.model/package.blood`, `workspace.blood`,
  `package.lock`;
- tests and claims: `weregild/*_tests.blood`, `weregild.pdf/*_tests.blood`,
  `weregild.billing/*_tests.blood`, `weregild.store/store_tests.blood`,
  `weregild.fuzz/targets_tests.blood`, `weregild.gates/*_tests.blood`,
  `weregild.model/model_tests.blood`, `CLAIMS.md`, `docs/STATUS.md`, `docs/phases/R0..R6`;
- verified in this review: `blood --db /tmp/wg-N5-db check weregild`, `lint`, `test weregild`,
  `run weregild.gates.main -- weregild` and `run weregild.gates.main -- --inv-map ...`
  (results in "Verification" below).

Not audited: the internals of third-party dependencies (`decimal`, `merkle`, `pdf`, `glotte`,
`aorte`, `coag.campaign`); only their manifests, pins and used API surface were inspected.
See "Dependency trust".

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
  `min_fraction: 3` to work around a glotte quirk (a `max_fraction` of 3 is its
  locale-default sentinel), and `Money` guarantees scale 3.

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
- `weregild/anchor.blood` (WER-28) adds an external anchor `Anchor { head, size, mac }`:
  `anchor_from_log(log, key)` computes the Merkle root and entry count plus a
  domain-separated keyed digest
  `hash_leaf("weregild-anchor-v1" || key || head || size_le)` through `pkg/merkle`;
  `Anchor.verify(anchor, log, key)` re-derives it and returns `true` only if head, size and
  mac all match and `log.verify()` holds. An empty key or an invalid log fails
  `std.Malformed` (`anchor_from_log`) / returns `false` (`verify`). Because the anchor is
  stored outside the log, a rollback to an older prefix, an append extension or a
  same-length rewrite fails verification even when the rewritten log is internally
  self-consistent (ten tests in `weregild/anchor_tests.blood`, six in
  `weregild.store/store_anchor_tests.blood`). **Assumption:** the mac is a keyed digest,
  **not HMAC** — `charnel` signing keys are unpublished — so its unforgeability rests on
  SHA-256 collision resistance (H-02) and on caller key secrecy. **Key handling:** the key
  is caller-supplied `[u8]`, never stored, derived or logged by weregild; an empty key is
  rejected; key length and generation are the caller's responsibility; keys must live
  outside the attacker's write scope, as must the persisted anchor (`store.save_anchor` /
  `store.load_anchor`, four-line `WEREGILD-ANCHOR<TAB>1` file).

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
  `std.sys.Fs.write_atomic` (temp + rename), so a failed write cannot truncate an existing
  target; `--number` and `--total` are plain text fields in the sample document, escaped by
  the PDF writer.
- Diagnostics that echo caller-supplied arguments (`net`, `amount`, `country`, `category`,
  `from`, `to`, `out`) go through `echo_arg`: control characters (< 0x20, 0x7F) become
  `?` and output is truncated to 64 characters plus `...`, so an argument cannot inject
  ANSI escapes or forged log lines.

### 11. Dependency trust and pins

- `package.lock` pins every dependency to a Git ref, a 40-hex commit and a BLAKE3 content
  hash:
  - `decimal`, `merkle`, `pdf`, `config`, `toml`, `verify` from `anomalyco/blood` tag
    `v0.0.29` (commit `e81cbcb1b714fe58b5f7105029795fb684385674`), Blood std packages;
  - `glotte` (`elcoosp/glotte` tag `v0.9.1`, commit `5ec2e3ab...`) with `glotte.data`;
  - `aorte` (`elcoosp/aorte` tag `v0.1.2`, commit `67ac477b...`), with `config` and `verify`;
  - `coag.campaign`, `coag.corpus`, `coag.cov`, `coag.fit`, `coag.report` (`elcoosp/coag`
    tag `v0.2.5`, commit `2a5559d5...`), fuzz campaign edge only.
- Capability grants are minimal: library deps are `caps: []`; `aorte` has
  `[.Env, .Fs, .Stdio, .Tty]`; `workspace.blood` grants `aorte -> config` only `.Env, .Fs`.
- No runtime network or FFI; the library and PDF writer are pure.

### 12. Wire JSON codecs (`weregild.wire`)

- Every document is compact RFC 8259 JSON with a fixed field order; `std.json.encode` and
  `std.json.decode` are the only serializer/parser, so caller text is escaped by `std.json`
  and never concatenated into JSON by hand. Decimal amounts are encoded as exact decimal
  strings at the currency's minor-unit scale, never binary float. The typed JSON structs
  use `deny_unknown_fields`, so duplicate or unknown fields are refused rather than
  silently dropped.
- Decoding is strict at the type boundary: a top-level or embedded currency code that does
  not match the marker `C` fails `WireError.CurrencyMismatch`; an unknown invoice status
  fails `WireError.InvalidStatus`; fractional digits beyond the currency's minor unit fail
  `decimal.Inexact` (no silent rounding); JSON syntax errors surface as `std.json.Bad`;
  `decode_usage_event` validates through `UsageEvent.new` (non-empty id/metric, positive
  quantity) and `decode_audit_entry` requires 64-hex digests through
  `merkle.Digest.from_hex` (`merkle.Error.InvalidHex` otherwise). A line item's `vat_bps`
  above `u32::MAX` is refused as `std.Malformed` before narrowing.
- Encoders carry a T1 `ensures` that the output starts with `{` and ends with `}`. Decoding
  accepts a shorter exact fractional part and pads with zeros; it never accepts a different
  currency code as a conversion.
- The wire API performs no I/O, has no cryptography of its own (audit digests are opaque
  hex fields validated by `pkg/merkle`), and cannot construct an invoice status outside
  the four enum variants.

### 13. Billing orchestrator (`weregild.billing`)

- The package is pure (`caps: []`) and composes only the conserving kernels: Draft invoice
  construction via `Invoice.add_line`, issue through the idempotent `InvoiceBook`, totals
  from `Invoice.totals`, audit entries from `AuditLog.append`, PDF bytes from
  `weregild.pdf.render_invoice`.
- Customer tax treatment is normalised per line before the invoice is built: reverse charge,
  export and exemption force `vat_bps` to `0`; domestic and intra-EU B2C keep the line's
  stated rate. This matches `tax.apply` and prevents a careless caller from charging VAT on
  a zero-rated supply by accident. It does not replace the caller's duty to pick the right
  country and treatment.
- `derive_key(customer, period)` builds a deterministic key `billing:<name>:<start>:<end>`
  when the caller passes an empty key. The key is a replay guard, not an authentication
  token: anyone who can call the book with the same key gets the recorded invoice back.
- A replay is decided on a clone of the book before mutation; no state, numbering or journal
  changes on replay, and the audit log and PDF are rebuilt deterministically from the
  recorded invoice so they are byte-identical (WER-19). A failed run (for example
  `EmptyInvoice`) records nothing in the book.
- `run` rebinds a fresh book to the requested Draft when the book does not already hold it,
  preserving the caller's sequence counter; callers should give each book a single owner,
  as with the base invoice book.

### 14. Durable store (`weregild.store`)

- This edge package declares `caps: [.Fs, .Clock]`; the pure library stays `caps: []`.
- Every write — `save_invoice`, `save_book`, `save_credit_ledger`, `save_events`,
  `save_audit`, `append_audit`, `save_invoice_with_audit`, `save_anchor`,
  `save_reconciliation`, `save_refund_journal`, `save_settled_journal` and
  `save_statement` — goes through a private `durable_write` that delegates to
  `std.sys.Fs.write_durable` with `std.os.SyncMode.Stable`: an exclusive sibling temporary
  file is written, the file is synced (`fsync` / `F_FULLFSYNC`), renamed over the target and
  the containing directory is synced (`std.sys.Fs.sync_dir_os`). A failure before the rename
  unlinks the temp and leaves the previous file intact; no `.tmp`/`.blood-tmp-*` file
  survives a successful save, and stale temp files are inert to loaders. WER-26 models this
  with deterministic failure injection (`Fs.FailRename`) and stale-temp inputs.
- Every document writer has a `_locked` twin that takes the `<path>.lock` existence lock
  around the write (`save_invoice_locked`, ..., `save_statement_locked`), and
  `lock_exclusive(path)` takes a kernel-held `flock` on `<path>.oslock` that the kernel
  releases on process death; `acquire_lock_ttl` steals a stale existence lock by recorded
  age.
- The on-disk format is deterministic line-based UTF-8 with tab-separated fields; text
  fields escape backslash, tab, newline and carriage return; decimals are exact decimal
  text. Loading is strict: a missing header, unknown/duplicate section, wrong row count,
  malformed decimal/u64, unknown status, invalid event or currency-code mismatch fails
  `std.Malformed`; a missing file fails `std.sys.IoError`.
- `save_audit` and `save_invoice_with_audit` verify the chain before writing, and
  `append_audit` requires the stored prefix to match the supplied log entry for entry (a
  diverging log fails `std.Malformed` and the file is not rewritten). Typed audit loaders
  (`load_audit`, `load_audit_payloads`, `load_audit_checked`) re-derive the chain from the
  payloads through `weregild.AuditLog` and compare every field; a tampered payload, seq,
  link hash or entry hash fails `StoreError.Tampered`, while `verify_audit_file` returns
  `false`. A mounted tamper test edits the stored bytes and expects both outcomes.
- Limits: the file and its directory are synced (`SyncMode.Stable`), so a crash before the
  file sync keeps the old file and a crash after the directory sync keeps the new one; a
  crash between the rename and the directory sync can lose the new directory entry on some
  filesystems. There is no multi-file transaction, and a concurrent plain `save_*` can
  still interleave with another (last rename wins) — use the `_locked` twins or
  `lock_exclusive`. A reader always sees a complete old or new file. Whole-file parsing
  means the entire document is in memory.
- An attacker who can rewrite the whole audit file and recompute every hash can produce a
  self-consistent document; anchor the head/root externally, as with the in-memory chain.
  `save_anchor`/`load_anchor` persist a `weregild.Anchor` atomically in a bounded four-line
  `WEREGILD-ANCHOR<TAB>1` file (`HEAD<TAB><64 hex>`, `SIZE<TAB><u64>`, `MAC<TAB><64 hex>`;
  file <= 512 bytes, line <= 128 bytes, canonical lowercase hex). Wrong magic/version,
  wrong line count, oversized lines, non-hex or non-canonical digest hex and bad size text
  fail `std.Malformed`. A valid-hex tampered mac still **loads**: `load_anchor` does not
  know the key, so callers must confirm with `Anchor.verify(anchor, log, key)`.

### 15. Fuzzing, campaign targets and gates (`weregild.fuzz`, `weregild.gates`)

- `weregild.fuzz` is a campaign-time edge with `caps: [.Clock, .Env, .Fs, .Scheduler,
  .Stdio]` (plus coag capabilities). Its nine targets (`MoneyParseTarget`,
  `MoneyAddTarget`, `AllocateTarget`, `TaxTarget`, `WireRoundTripTarget`,
  `InvoiceTotalsTarget`, `MoneyWireTarget`, `WireDecodeTarget`, `PdfTarget`) exercise
  WER-01/06/07/08/09/11/15/16/19 over seeded fixed tape inputs from outside the pure library; the
  library remains pure and no campaign code is reachable from the library API. The targets
  report failures through declared `verify.FailureId` tokens; a run writes a JSON evidence
  file and appends a per-target ledger under the work directory. The work directory and
  output path are caller-supplied CLI arguments.
- `weregild.gates` is a read-only scanner edge (`caps: [.Fs, .Env, .Stdio, .Process]`). The
  G0 no-float scanner, the INV-id gate, the API-coverage gate and the WER-17 trap-audit
  gate (`--trap-audit`, 237 sites, 237 allowlisted in `proof/trap_allowlist.txt`) are
  token-level lexers (no regex) that skip comments and string literals; they never execute
  scanned source and never write files. The INV-id gate scans test declarations, preceding standalone comments and
  the first body comment block, and rejects near-miss tokens such as `WER-1x` or embedded
  identifiers (WER-25, covered by `weregild.gates/invmap_tests.blood`). The API-coverage
  gate (`--api-coverage weregild`) scans every non-test `pub fn` in package `weregild` and
  requires each to be mapped to at least one INV-id in a hardened string table
  (`API_TABLE`, 220 rows; see `proof/API_COVERAGE.md`). Its output is advisory until a CI
  step runs it; a missing INV-id or uncovered public function exits `1` and the finish gate
  is part of the repository workflow.
- `weregild.model` is a pure reference model (`caps: []`) with no I/O and no dependency on
  kernel code paths; its differential tests are evidence, not a runtime trust boundary.

### 16. Proof-first discipline

- `SPEC.md` is the frozen semantics and `inv.toml` is the invariant registry: 40 invariants
  (WER-01..WER-40), each with a tier, target tier, mechanism, artifact and gate. Current
  tier counts are reported in `docs/STATUS.md` (T0: 6, T2: 1, T3: 32, T4: 1) and audited
  in `proof/TIER_AUDIT.md`; every T4 entry carries a `justification` (WER-21's third-party
  CLDR data is the only T4 entry).
- Every claimed invariant is backed by at least one of: a compiler/type-level construction
  (currency type parameters, private `Money` fields, `linear OneShotKey`, typed invoice
  states), a T1 `ensures` contract (see `docs/CONTRACTS.md` and the signatures in
  `docs/API.md`), a bounded exhaustive/model-checked differential against
  `weregild.model`, an unbounded SMT-LIB2 proof (`proof/smt/*.smt2`: 40 files / 269
  obligations on the current tree, including `wer28_anchor.smt2`, all `unsat` under Z3
  `5.5.0 - 64 bit`, see
  `docs/SMT_PROOFS.md`), an external Python-decimal differential oracle
  (`fixtures/goldens.json`, 52,116 entries, 0 failures, see `docs/ORACLE.md`), a paper
  lemma (`docs/LEMMAS.md`, none machine-checked), or a justified T4 campaign
  (`weregild/fuzz_tests.blood` and `weregild.fuzz`).
- **SMT model caveat:** each `proof/smt/*.smt2` file proves a statement about a manual
  encoding of the kernel's logic (transition table, journal rule, hash structure, integer
  rounding/allocation). The link from that model back to the Blood implementation is the
  T2 differential/FSM/exhaustive artifacts and the dependency assumptions in
  `PROOF_HOLES.md` (H-01 `decimal`, H-02 `merkle`, H-06 `std.crypto`, H-07
  `minor_units <= 28`, H-10 toolchain). The volume-tier monotonicity proof assumes
  non-decreasing unit prices (`p1 <= p2`); volume pricing is not monotone in general.
- Every test must cite an INV-id (enforced by the INV-id gate); the current map is
  `proof/INV_MAP.md`, and every public function of package `weregild` is mapped to an
  INV-id by the API-coverage gate (`proof/API_COVERAGE.md`). `PROOF_HOLES.md` lists the
  accepted dependency/model holes (H-01 `decimal`, H-02 `merkle`, H-07 scale bound, H-10
  toolchain); none is a hidden escape from the declared error surfaces.
- A property is not "proved" merely because a test passes: artifacts under `proof/` are
  deterministic summaries of bounded domains, and the tier ladder only lowers with a
  mechanism change. The honest gaps are listed in `PROOF_HOLES.md`, `docs/TRAP_AUDIT.md`
  (83 trap sites audited, 0 open), `docs/LEMMAS.md` and `proof/TIER_AUDIT.md`.

## Residual risks and limitations

| Risk | Current state | What the integrator must do |
|---|---|---|
| **No signing keys yet** | The audit chain is an unkeyed SHA-256 hash chain. `charnel` (signing keys) is unpublished, so no signature/MAC/timestamp is attached to entries or roots. Anyone who can rewrite the stored log can recompute a valid chain. | Persist the log and anchor the head/root (`AuditLog.head`, `tree_head`, `digest_hex`) in a separate trusted store (e.g. periodic publication or an append-only external witness). Treat the chain as tamper-*evident* only against partial edits, not proof of authorship. Add signatures when charnel lands. |
| **Pre-alpha crypto dependency** | `pkg/merkle` (and Blood crypto generally) is pre-alpha and unaudited. The chain relies on its SHA-256 `hash_leaf`/`hash_node` and Merkle inclusion proofs. | Do not treat the audit trail as a production-grade cryptographic commitment until merkle is audited; keep the design swappable. |
| **In-memory model plus a local store, no database** | `AuditLog`, `InvoiceBook`, `UsageLedger` live in process memory; `weregild.store` persists invoices, books (`@book`), credit ledgers (`@credit`), events, audit sections, anchors, reconciliation and refund journals (`@recon`/`@refunds`), settled journals (`@settled`) and statements (`@statement`) as whole local files, so an `InvoiceBook`'s sequence counter and idempotency journal can be saved and restored; there is no database, transaction, query or streaming API. | Own your recovery policy: persist what you need, restore on boot, and make the write + key record atomic in your store. The store edge gives durable atomic replacement for one file, not a multi-file transaction. |
| **Concurrency control is cooperative** | Mutable values (`mut InvoiceBook`, `mut UsageLedger`, `mut AuditLog`) are not synchronised; the store's locked writers take `<path>.lock` (or the caller takes the kernel-held `lock_exclusive` `flock`) and the plain `save_*` writers stay advisory. | Serialise access per book/log/ledger through the locked writers or `lock_exclusive` (single writer per path); allocate number series from one owner. |
| **Idempotency scope** | Replay detection is per book and by exact key string; a key reused with a different command returns the recorded invoice rather than raising a misuse error. Keys have no expiry and no cryptographic binding to request content. | Use one key per logical request, never reuse keys, bound journal growth in your storage layer, and validate that a replay's returned invoice is the one the caller expects. |
| **Not a PSP / no auth** | No payment capture, card data, caller authentication, authorisation, TLS or multi-tenant isolation. | Keep those responsibilities in the surrounding service; never expose the CLI or library directly to untrusted users without your own controls. |
| **Static tax and FX data** | VAT table is a December 2026 snapshot (one reduced rate per member state; second reduced rates not represented) and FX rates are fixed compile-time literals labelled `2026-12-24`; `FxTable.from_date` can relabel the same rates with any date. | Treat rates as of the snapshot date; refresh them and your legal/tax review before real billing. Record the table date you actually used. |
| **Custom currencies** | Built-in markers have minor units 0–3. A custom `Currency` with `minor_units > 4` would not format correctly through glotte (fraction cap), and any custom type is trusted caller code. | Define custom currency markers carefully; prefer the 27 built-in markers. |
| **Numeric limits** | `decimal.Decimal` scale is bounded at 28; `Money.minor` is `i64`; arithmetic fails `std.Overflow` rather than saturating. Quantities with more than 28 significant scale digits are refused. | Validate magnitudes and precision at your boundary; handle `std.Overflow`/`decimal.InvalidScale` as rejected input, never retry blindly. |
| **Usage ledger growth / DoS** | `UsageLedger.ingest` scans the ledger linearly and `total`/`total_between` scan all events; ids, metrics and payload sizes are unbounded strings, and there are no rate limits. | Bound event size and count, rate-limit ingestion, and partition ledgers per tenant/period before real traffic. |
| **PDF output limits** | Escaping prevents literal-string breakout, but the writer has no encryption, no digital signature, no PDF/A, no page overflow handling (long lines or many lines overlap/clip) and writes raw UTF-8 bytes into Helvetica literal strings (no WinAnsi/Unicode font encoding; built-in Type1 Helvetica only renders Latin-1 glyphs). | Do not rely on PDFs as signed/authenticated documents; authenticate via the audit trail/your service. Keep names/lines short and ASCII-safe for rendering. |
| **CLI file writes** | `invoice --out PATH` writes atomically to any path the user can write; `tax`/`fx` diagnostics sanitise caller arguments (control chars to `?`, 64-char cap) and exit 1, aorte usage failures exit 2. Residual: the path is not audited, and `--number`/`--total` are unvalidated free text written into the sample PDF (escaped). | Run the CLI as a trusted local tool with trusted arguments; for automation prefer the library and check the error variants. |
| **Third-party code not audited** | `glotte`, `aorte` and the Blood `decimal`/`merkle`/`pdf` packages were reviewed only at manifest and API-use level. Git tags are mutable; the lockfile commit + hash is the actual pin. | Keep `package.lock` committed and verify hashes on update; review upstream changes before bumping. Do not add network, FFI or crypto deps to the library package. |
| **No secret material** | The library stores no secrets; hashes are of payloads that may themselves be sensitive (invoice data). | Avoid putting secrets in audit payloads; payloads are not encrypted. |
| **Audit payload canonicalisation** | Payloads are opaque `str`; the chain does not define a canonical serialisation. | Serialise payloads deterministically before appending, so independent verifiers hash the same bytes. |
| **Store atomicity and durability** | `weregild.store` writes through `durable_write` (`std.sys.Fs.write_durable`, `SyncMode.Stable`: temp + `fsync`/`F_FULLFSYNC` + rename + directory sync) and leaves either the old or new file; documents are bounded (16 MiB file, 128 KiB line, 64 KiB escaped field, range-checked counts), and the loader still buffers the whole file with `read_text` before the size check. Locked writers and `lock_exclusive` serialise cooperating writers only; the target path is not audited and the caller supplies any path under `.Fs`. | Use the `_locked` writers or `lock_exclusive` for cooperating writers, check file metadata size at the embedding edge for untrusted files, and anchor the stored audit head externally against whole-file rewrites. |
| **Wire JSON is syntactic, not authenticated** | The wire codecs validate currency, status, scale and types and cap decoder input at `MAX_DECODE_BYTES` (4 MiB), but `encode_*` is uncapped (a caller can encode a document `decode_*` will refuse), JSON carries no signature/MAC (the `"schema":1` field the ageing report, reconciliation, settled journal and statement carry pins their field set and order, not integrity or provenance), and a canonical encoder output can be edited to any valid value of the same type. | Split or stream documents larger than 4 MiB at the application boundary, authenticate/authorise transport at your service boundary, tag schema versions yourself for the documents that still carry none, and verify business invariants (idempotency keys, totals) after decoding. |
| **Billing DB-key derivation** | `billing.derive_key` is deterministic from customer name and period; two different runs for the same customer and period reuse the same key (by design, replay), and two customers with the same name share a key namespace. | Use explicit unique keys when the customer name/period is not unique, and never rely on the derived key as an authentication or uniqueness token. |
| **Fuzzing is T4 residue** | The `weregild.fuzz` campaign and `fuzz_tests.blood` are seeded, bounded reproducible searches; they can miss inputs outside the generated domain and prove no unbounded property. | Keep the campaign in CI as a regression net, not a proof; treat T2 model differentials and T1 contracts as the machine-checked evidence. Do not run untrusted campaign arguments as a privileged process. |
| **Gate findings are advisory** | `weregild.gates.main` exits non-zero on findings but is a separate binary; nothing in the library stops a build that ignores its exit code. The scanners skip comments and string literals by design and are not a general static analyser. | Wire all four gates (`G0`, `--inv-map`, `--api-coverage` and `--trap-audit`) into the repository's CI/finish gate and fail the build on a non-zero exit; review manual trade-offs for any code the token scanner cannot see. |
| **SMT proofs are model-level** | `proof/smt/*.smt2` proves mathematical statements over hand-written encodings of the kernel logic (transition table, journal, hash structure, integer arithmetic), not over the Blood code. The model-to-kernel link is the T2 differential/FSM evidence and the H-01/H-02/H-06/H-07/H-10 assumptions. Volume-tier monotonicity is proved only for non-decreasing unit prices (`p1 <= p2`). | Treat T3 as "the statement is machine-checked under the stated encoding", not end-to-end verification; keep the T2 differentials and re-run `sh proof/smt/run.sh` on changes, and enforce non-decreasing volume prices if you rely on monotonic bills. |
| **Typed invoice is a compile-time layer** | `weregild.typed_invoice` (if present) rejects illegal transitions at compile time, but it wraps the runtime `InvoiceStatus` enum; callers can still use the untyped API, and the pinned compiler's acceptance is the evidence for its rejection cases. | Prefer `TypedInvoice` in new code, and keep the runtime status checks as the backstop for deserialised or untyped values. |

## Verification

Commands run from the repository root with the isolated lane store:

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood --db /tmp/wg-T2-db check
blood --db /tmp/wg-T2-db lint
blood --db /tmp/wg-T2-db test
blood --db /tmp/wg-T2-db run weregild.gates.main -- weregild
blood --db /tmp/wg-T2-db run weregild.gates.main -- --api-coverage weregild
blood --db /tmp/wg-T2-db run weregild.gates.main -- --inv-map \
  weregild weregild.model weregild.pdf weregild.cli weregild.billing \
  weregild.store weregild.fuzz weregild.bench weregild.gates
blood --db /tmp/wg-T2-db run weregild.gates.main -- --trap-audit
sh proof/smt/run.sh
```

Observed at the WAVE 14 snapshot (test count includes all nine workspace members):

- `check`: `ok`;
- `lint`: `ok: 0 lint findings`;
- `test`: 549 passed, 0 failed across the workspace test files (eight coag target
  regression tests, eight property tests, the W9 financial edge suite, the W10 adversarial
  edge suite, the W12/W13 wire and store adversarial suites, the oracle differential and
  the budget suites included);
- `weregild.gates.main -- weregild`: `G0 no-float: OK (45 files scanned)`;
- `weregild.gates.main -- --api-coverage weregild`: `API coverage gate: OK (162/162 public
  functions mapped, 162 entries, 0 uncovered, 0 stale)`;
- `weregild.gates.main -- --inv-map ...`: `INV-id gate: OK (678 tests scanned)` with
  `missing INV-id: 0`; `proof/INV_MAP.md` is the last checked-in map snapshot (regenerate
  it with `--inv-map --map`);
- `weregild.gates.main -- --trap-audit`: `trap audit gate: OK (54 sites, 54 allowlisted,
  0 unreviewed, 0 stale)`;
- `sh proof/smt/run.sh`: `files=40 checks=269 failed=0`, every obligation `unsat` under Z3
  `5.5.0 - 64 bit`.

The G0 scan, the INV-id gate, the API-coverage gate, the SMT runner and the per-mitigation
tests named in `CLAIMS.md` are the evidence for the claims above. The stamping commands in
this review use the isolated `/tmp/wg-T2-db` store so parallel lane work does not contend.

## Summary

At this stage weregild is safe to use as an **in-process calculation and record-keeping
engine with trusted callers**: money is exact and typed, illegal invoice transitions and
malformed usage events are refused, tax and FX failures are explicit rather than silently
zero, wire JSON is canonical and strict, the billing orchestrator composes only conserving
kernels, the audit chain and the local store detect partial edits, the external audit anchor
(`weregild.anchor`, WAVE 20-21) detects rollback/extension/rewrite when its key and the
anchor file are held outside the attacker's write scope, PDF text is escaped and paginated
deterministically, and the fuzz/gates edges are token-level or seeded and reproducible. It
is **not yet a production security boundary on its own**: the anchor's mac is a keyed
digest rather than HMAC and there is no `charnel`-backed signing per entry, no caller
authentication, and the Merkle dependency is pre-alpha (the store's writes are durable and
its writers can be serialised by the single-writer lock, but only cooperatively).
Those gaps are integration responsibilities and are listed above so they are not mistaken
for library guarantees.

## Wave 13 review (trust-boundary hardening)

Source-level review of the wire codecs (`weregild/wire.blood`), the durable store adapter
(`weregild.store/store.blood`) and the CLI edge (`weregild.cli/main.blood`) against attacker
controlled JSON, attacker controlled store files and attacker controlled CLI arguments.
Adversarial tests live in `weregild/wire_adversarial_tests.blood` and
`weregild.store/store_adversarial_tests.blood` (all citing WER-15/17/26).

### Findings and fixes

1. **Store parsed `LINES` / `COUNT` before bounding it (high, fixed).** A hostile document
   declaring `LINES 18446744073709551615` (or `COUNT` in `@events`/`@audit`) made
   `4u64 + count` / `1u64 + count` / `2u64 * count` overflow; the native build trapped with
   `blood trap: integer_overflow` in `parse_invoice_section` (WER-17 violation, reachable
   from every load path). Each section now range-checks the declared count against the
   parsed row count (`count > rows.len()`, `count > (rows.len() - 1) / 2`) before any
   arithmetic or `Vec.with_capacity`, turning the input into `std.Malformed`. Tested with
   `u64::MAX` in all three sections and in `verify_audit_file`.
2. **Wire decoders had no input-size bound (medium, fixed).** `std.json.decode` accepted a
   ~9 MB invoice with 100,000 line items and parsed all of them before any semantic check;
   a multi-megabyte amount string was also fully allocated before `Money.parse` refused it.
   `weregild.wire` now exports `MAX_DECODE_BYTES = 4 MiB` and every public decoder
   (`decode_money`, `decode_line_item`, `decode_totals`, `decode_invoice`,
   `decode_usage_event`, `decode_audit_entry`) returns `std.Malformed` before JSON parsing
   when `json.len()` exceeds the cap. `decode_audit_entry`'s declared `fails` set gained
   `std.Malformed`; the `ensures` clauses are unchanged. Tested just-over-cap payloads for
   all six entry points, a 4,000,000-byte description that still decodes, and a
   4,194,304+ byte valid line item that is refused.
3. **Store format had no size bounds (medium, fixed).** `split_doc` now rejects documents
   over 16 MiB (`MAX_DOC_BYTES`) and lines over 128 KiB (`MAX_LINE_BYTES`) with
   `std.Malformed`; the builders refuse text fields whose escaped form exceeds 64 KiB
   (`MAX_FIELD_BYTES`), so a save can never write a document the loader will refuse.
   Tested oversized lines, oversized saved descriptions (target preserved on failure),
   out-of-range numeric fields (`vat_bps > u32::MAX`, overflowing decimal, overflowing
   count) and a 17 MB document.
4. **CLI echoed untrusted arguments with raw control characters (low, fixed).** `tax` and
   `fx` diagnostics interpolated `net`/`amount`/`country`/`category`/`from`/`to` directly
   into stdout, letting an attacker-controlled argument inject ANSI escape sequences or
   newlines into a terminal/log and amplify output. A `echo_arg` helper replaces control
   characters (`< 0x20`, `0x7F`) with `?`, keeps UTF-8 text, and truncates the echo to 64
   characters (plus `...`). Applied to every diagnostic and status line in
   `weregild.cli/main.blood`.
5. **CLI `invoice --out` truncated the target before writing (low, fixed).**
   `std.sys.Fs.write` opens with truncation, so a failed or interrupted write destroyed an
   existing PDF. The CLI now uses `std.sys.Fs.write_atomic` (temp + rename) for `--out`.

### Verified without code change

- **Duplicate keys and unknown fields:** every wire JSON struct carries
  `@std.Json(deny_unknown_fields)`; duplicate `number`/`status`/line-description keys and
  unknown nested fields are rejected (existing adversarial test).
- **Deep nesting:** 20,000 nested arrays/objects in both known and unknown fields are
  rejected with a declared error (no stack overflow or trap), complementing the 500-deep
  test.
- **Store magic/version, truncation, invalid currency codes, escapes:** wrong magic,
  wrong version, wrong separator, empty files, blank lines, leading/indented whitespace,
  trailing whitespace, dangling backslash escapes, unknown escape letters, short `LINE`
  rows and invalid currency codes (`eur`, `EU1`, `EURO`, `E R`, empty) all fail
  `std.Malformed`; a missing file and a directory path both fail `std.sys.IoError` cleanly
  (tested for `load_invoice`, `load_events`, `load_audit`, `verify_audit_file`).
- **Store paths and temp naming:** saving and loading invoices, events and audit files in a
  directory and file name containing spaces and Unicode (`facture été 2026 (final).wg`)
  round-trips with no temp leftovers. A failed save over a directory preserves the
  directory and its contents; a failed validation save leaves the prior target
  byte-identical; pre-existing unrelated temp-looking sibling files
  (`doc.wg.tmp`, `.doc.wg.blood-tmp-0-0`) are never deleted by a successful or failed save.
- **PDF text escaping** remains as reviewed: `--number`/`--total` are escaped into PDF
  literal strings by `weregild.pdf.escape_pdf_text`, so CLI text cannot break the content
  stream.

### Residual risks after Wave 13

- **Wire size cap is a policy boundary:** `encode_*` has no cap, so a caller can encode a
  document that `decode_*` will refuse (`std.Malformed`). Split or stream documents larger
  than 4 MiB at the application boundary, and authenticate transport separately (JSON is
  still unauthenticated).
- **Store read path buffers before checking size:** `load_*` calls `std.sys.Fs.read_text`
  before the 16 MiB check in `split_doc`, so a multi-gigabyte file still allocates in
  memory. Use a size check on file metadata at the embedding edge if files are untrusted.
- **Store audit is still self-consistent under whole-file rewrite:** an attacker who can
  rewrite payloads and recompute the chain produces a valid file; anchor the head/root
  externally. `write_durable` now syncs the file and directory before the rename and no cross-writer lock.
- **CLI is still a trusted local tool:** `--out PATH` writes to any path the caller can
  write (now atomically), and `--number`/`--total` are unvalidated free text echoed into
  the sample PDF. Do not expose the CLI directly to untrusted users.
- **`std.json` and `std.sys.Fs` internals were not audited:** the 4 MiB pre-check bounds
  what reaches `std.json.decode`; the probes confirm deep nesting, duplicate keys and
  unknown fields fail with declared errors on Blood 0.0.25, but the toolchain remains an
  assumption (H-10).

### Wave 13 verification

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood --db /tmp/wg-V1-db check weregild weregild.store weregild.cli
blood --db /tmp/wg-V1-db lint
blood --db /tmp/wg-V1-db test weregild weregild.store weregild.cli
blood --db /tmp/wg-V1-db run weregild.gates.main -- --inv-map weregild
blood --db /tmp/wg-V1-db run weregild.gates.main -- weregild
blood --db /tmp/wg-V1-db run weregild.gates.main -- --api-coverage weregild
```

Observed: `check` ok; `lint` `0 lint findings`; lane tests pass (incl. 12 wire adversarial,
34 store tests); INV-id gate `OK` on `weregild` (and on `weregild.store`/`weregild.cli`);
G0 no-float `OK (45 files scanned)`; API coverage `OK (162/162 public functions mapped, 0
uncovered, 0 stale)`.

## Wave 17 security review

Lane Z2 review of three attack surfaces with new deterministic adversarial tests (21 tests,
183 assertions, all citing existing INV-ids in `inv.toml`; artifact
`proof/security_w17.json`): PDF write-path injection (WER-16/WER-17), idempotency replay
and key-string attacks (WER-02/WER-19/WER-13), and store tamper/rollback (WER-26/WER-05).
Tests: `weregild/pdf_injection_tests.blood`, `weregild/security_idempotency_tests.blood`,
`weregild.billing/billing_security_tests.blood`, `weregild.store/store_security_tests.blood`.

### Findings

1. **PDF write path resists literal-string breakout and object injection (WER-16/WER-17).**
   Hostile text containing `) Tj ET`, parentheses, backslashes, `obj`/`endobj`/`stream`/
   `xref`/`startxref` keywords, a fake xref section, a line equal to `%%EOF`, raw newline/
   CR/tab and control bytes (0x01, 0x07, 0x7F) was placed in every `InvoiceDoc` field,
   line and item column. Every emitted document still parses and validates through
   `pkg/pdf` with the expected page count, its top-level object line count and its single
   `xref`/`startxref`/final `%%EOF` match a benign baseline, and the extracted text
   round-trips each input exactly. `escape_pdf_text` is total and leaves empty input empty.
2. **Invoice book idempotency is stable under replay storms and key-string tricks
   (WER-02).** Replaying one key five times (even with a different command) returns the
   recorded invoice as `Replayed`; invoice state, journal size and sequence counter are
   unchanged. The same key text on two independent books applies once per book. Key text
   compares byte-exactly for unicode, trailing whitespace and the empty string (an empty
   key is a normal journal key at this layer; billing derives one when the caller passes
   it). `OneShotKey` consumption cannot double-apply; failed commands record nothing.
3. **Billing derived keys and cross-period replay hold post-W16 (WER-19/WER-02).**
   `derive_key` separates period, customer name, delimiter characters, trailing space and
   unicode. With an empty caller key three periods apply independently and the journal is
   preserved; replaying each period returns that period's invoice, totals and identical
   PDF bytes. An explicit key replayed five times across changing periods returns the first
   invoice each time; the same key on two books is independent.
4. **Usage ids are byte-exact and malformed ids rejected (WER-13).** Unicode ids are
   accepted and deduplicated; a near-identical id (different trailing space or Latin
   `e`) is a distinct event; duplicate payload is `Duplicate`, changed payload `Conflict`;
   empty id and empty metric fail `UsageError`.
5. **Store detects partial tamper and truncation, but not rollback (WER-26/WER-05).**
   Editing a stored audit payload or an entry hash makes `verify_audit_file` return false
   and typed loads fail `StoreError.Tampered`. Dropping a trailing row from an audit or
   invoice file fails `std.Malformed`. Writing a valid older copy back over the file loads
   and self-verifies, but its head/root differ from the newer file: rollback is only
   detectable by anchoring the head/root outside the file, which remains the caller's
   responsibility. An invoice file loaded with a mismatched currency fails `std.Malformed`.

### Residual risks after Wave 17

- **Rollback is undetectable in-file (anchor now available, WER-28):** the hash chain is
  unkeyed and a whole valid older file is self-consistent. Use
  `weregild.anchor_from_log(log, key)` and persist the `Anchor` with
  `weregild.store.save_anchor` outside the log's write scope; reload it with
  `load_anchor` and confirm with `Anchor.verify(anchor, log, key)`. Do not treat the stored
  file alone as proof of recency. The anchor's mac is a keyed digest, not HMAC (see
  Wave 20-21 below).
- **Idempotency memory is process-local:** the journal is not persisted by
  `weregild.store`, so a restart forgets applied keys; keys have no expiry and the journal
  grows unbounded in memory. Own the persistent journal and bound its growth.
- **Key text is an identity, not a capability:** anyone who can call the book with the same
  key text gets the recorded invoice back; keys are not authenticated or bound to request
  content, and a reused key with a different command returns the recorded invoice.
- **PDF output is structurally safe but unsigned:** escaping prevents breakout; there is
  still no encryption, signature, PDF/A or font-embedding guarantee, and escaped control
  bytes round-trip through extraction without rendering in standard Type1 Helvetica.
- **Store masks are structural only:** a structural truncation fails `Malformed`, but a
  well-formed file with rewritten hashes needs external anchoring as before.

### Wave 17 verification

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood --db /tmp/wg-Z2-db check weregild weregild.billing weregild.store
blood --db /tmp/wg-Z2-db lint
blood --db /tmp/wg-Z2-db test weregild.pdf weregild weregild.billing weregild.store
blood --db /tmp/wg-Z2-db run weregild.gates.main -- --inv-map \
  weregild weregild.model weregild.pdf weregild.cli weregild.billing \
  weregild.store weregild.fuzz weregild.bench weregild.gates
```

Observed: `check` ok; `lint` `0 lint findings`; tests `weregild.pdf` 46 passed,
`weregild` 388 passed, `weregild.billing` 39 passed, `weregild.store` 40 passed, 0 failed;
INV-id gate `OK (645 tests scanned)`. All 183 new assertions pass with 0 failures.

## Wave 20-21 security review (external audit anchor, WER-28)

Lane D3 documentation review of the anchor module (`weregild/anchor.blood`), its store
persistence (`weregild.store.save_anchor` / `load_anchor`) and the `WER-28` registry row.
New deterministic tests: ten in `weregild/anchor_tests.blood` and six in
`weregild.store/store_anchor_tests.blood`, all citing WER-05 (see caveat below); evidence
summary in `proof/wer05_anchor.json` (77 checks, 0 failures).

### What the anchor guarantees

- **Rollback detection.** `Anchor.verify(anchor, log, key)` is false when `log` is a
  shorter valid prefix of the anchored log: the anchored `size` (and root) differ. Same for
  a rolled-back log file paired with a newer anchor.
- **Extension detection.** Appending entries after an anchor changes `size` and root, so
  the old anchor fails verification; a fresh anchor verifies.
- **Rewrite detection.** A same-length rewrite with recomputed hashes yields a different
  Merkle root and different mac; the old anchor fails both `verify` and `matches`.
- **Key separation.** Two keys over the same log produce different macs (the key is inside
  the hashed preimage); an anchor built under key A fails verification under key B, and the
  attacker cannot recompute the mac without the key.
- **Empty key refused.** `anchor_from_log` fails `std.Malformed` on a zero-length key
  (empty keys would make the mac unkeyed), and `Anchor.verify` returns `false` on an empty
  key or an invalid log.
- **Empty log.** Anchors to `head = Digest.zero()`, `size = 0`; that anchor verifies the
  empty log and fails against any non-empty log.
- **Anchor file tamper.** `store.load_anchor` rejects wrong magic/version, wrong line
  count, lines > 128 bytes, files > 512 bytes, non-hex or non-canonical digest hex and bad
  size text with `std.Malformed`. A valid-hex tampered mac loads but fails
  `Anchor.verify` and `Anchor.matches` (the loader has no key).

### Keyed-digest assumption and key handling

- **Not HMAC.** The mac is `hash_leaf("weregild-anchor-v1" || key || head || size_le)`
  through `pkg/merkle` SHA-256. `charnel` signing keys are unpublished, so this is a
  domain-separated keyed digest, not a standardized MAC. Security rests on SHA-256
  collision resistance (H-02/H-06) and on key secrecy; treat it as a T4 assumption until
  `charnel` lands and an HMAC/signature exists.
- **Caller-owned key.** The key is a `[u8]` supplied on every call; weregild never stores,
  derives, logs or exports it. Use a uniformly random key of at least 32 bytes from the
  embedding service's secret store, keep it out of the log/anchor file and away from store
  files, and rotate by re-anchoring. An empty key is refused; short or predictable keys
  weaken the digest.
- **Verification is the caller's obligation.** `load_anchor` validates structure only.
  Always call `Anchor.verify(anchor, log, key)` after loading and treat `false` as a
  tamper/rollback alarm (fail closed); `Anchor.verify` never fails, it returns `bool`.
- **Anchor storage must be outside the attacker's write scope.** An attacker who can
  replace both the log file and its anchor file with an older consistent pair replays an
  old state; the key prevents forging a *new* anchor but does not prevent rolling back the
  pair. Keep the anchor in a trusted store (separate location, protected permissions, or
  another system) and compare against the recorded head/size before trusting a log.

### Caveats and remaining gaps

- The anchor tests in `weregild/anchor_tests.blood` and
  `weregild.store/store_anchor_tests.blood` cite `WER-05` in their `// INV-id:` comments;
  the dedicated registry entry `WER-28` exists, but the test comments and the
  `API_TABLE` rows for `anchor_from_log`, `Anchor.verify`, `Anchor.matches` and
  `Anchor.inspect` are mapped to `WER-05`. Not a gap in coverage, but the mapping should
  cite `WER-28` in a later lane.
- `WER-28` is T2 / status `stated`: the T2 test suite and the model proof
  `proof/smt/wer28_anchor.smt2` (10 obligations, all `unsat` under Z3 `5.5.0 - 64 bit`)
  exist on the current tree, while the hashed artifact `proof/wer28_anchor.json` and the
  T3 promotion have not landed in `inv.toml` yet.
- No trusted timestamp: the anchor proves consistency with a head the caller recorded
  earlier, not *when* the log was written. Combine with a timestamping service if recency
  must be proven to a third party.
- The anchor covers the audit log only, not the invoice/book/event store files; those
  files still need their own independent integrity check.

### Wave 20-21 verification

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood --db /tmp/wg-D3-db test weregild weregild.store
sh proof/smt/run.sh
blood --db /tmp/wg-D3-db run weregild.gates.main -- --api-coverage weregild
blood --db /tmp/wg-D3-db run weregild.gates.main -- --inv-map \
  weregild weregild.model weregild.pdf weregild.cli weregild.billing \
  weregild.store weregild.fuzz weregild.bench weregild.gates
```

Observed on the WAVE 21 tree: `sh proof/smt/run.sh` -> `files=40 checks=269 failed=0`
(`wer28_anchor.smt2` 10 checks, all `unsat`); API coverage `OK (162/162 public functions
mapped, 162 entries, 0 uncovered, 0 stale)`; INV-id gate `OK (678 tests scanned)`.

## Wave 23 review (`Money.write` writer and amount text trust boundary)

`Money.write(m, out)` appends `code`, one space and `Decimal.to_str(amount)` to a caller
`std.bytes.Bytes`. It introduces no new input surface: the currency code is a compile-time
constant from the `Currency` trait and the amount is an exact 96-bit mantissa decimal, so
the appended text cannot carry a delimiter, control byte or attacker-chosen length. The
output equals `Money.format(m)`, which is what the anchors/WER-21 goldens already pin.

Reviewed boundary and tests:
- `adv money write appends formattable text on a reused buffer for every scale` (WER-18,
  WER-08): stale buffer content after `clear` never survives, the bytes equal `format`,
  and each written amount re-parses to the same minor units for EUR/JPY/KWD.
- `adv money parse refuses digits beyond minor units and exponent forms stay exact`
  (WER-08): sub-minor digits fail `decimal.Inexact`, `1e3` is exact, `-0.00` normalises to
  a non-negative zero, and `"12,34"` / `""` fail a declared `std.Malformed` (no trap).
- `budget money write is allocation free` (WER-20): 1,000 writes into a 64-byte reusable
  buffer perform exactly one allocation (the caller's buffer) and none per write.

Residual: the writer is not a sanitiser — callers emitting amount text into a PDF or a
CSV must still escape for that medium (the PDF path does, `escape_pdf_text`), and
`Money.parse` remains strict about grouping separators (`docs/LIMITS.md` §16).

## Wave 25 security review (wire-decode trust boundary)

Scope: the public decoders of `weregild.wire` (`decode_money`, `decode_line_item`,
`decode_totals`, `decode_invoice`, `decode_book`, `decode_usage_event`,
`decode_audit_entry`) fed attacker-controlled JSON up to the 4 MiB cap.

### Finding (fixed)

- **`decode_book` accepted `"seq": 18446744073709551615` and the next
  `InvoiceBook.next_number` trapped with `integer_overflow`** (`weregild/invoice.blood:427`).
  A decoder that returns a value which later traps on legal use is a denial-of-service path
  through the trust boundary; the wrap of the `seq += 1` counter is also a numbering reset.
  Fix: `InvoiceBook.from_parts` now refuses a counter at `u64::MAX` with `std.Malformed`
  (the wire decoder and the store loader both go through it), so every accepted book can
  advance at least once. Regression test: `wire adversarial book seq at u64 max is refused
  as Malformed` (WER-22) also pins that `u64::MAX - 1` decodes and yields the exact next
  number `INV-18446744073709551615`.

### Re-verified without change

- Size cap: inputs over `MAX_DECODE_BYTES` (4 MiB) fail `std.Malformed` before
  `std.json.decode`; an in-cap payload still decodes (existing tests).
- `deny_unknown_fields` on every JSON struct; wrong JSON types are rejected, never coerced.
- `vat_bps` is range-checked against `u32::MAX` before `to_u32`; decimals use
  `parse_exact` (no silent rounding); currency mismatch and unknown statuses fail
  `WireError`.
- Usage events: `at` is only ever compared (`>= from && < to`), never used in arithmetic,
  so a `u64::MAX` timestamp cannot overflow a window. Audit entries: `seq` is compared, not
  incremented, inside verification.
- 100k-element arrays and deep nesting fail a declared error without trapping.

### Residual (unchanged, documented)

Wire JSON is syntactic: no signature, no schema version on most documents (the ageing report, reconciliation, settled journal and statement carry `"schema":1`), `encode_*` is uncapped, and
`decode_totals`/`decode_invoice` do not re-derive business invariants (an edited payload
with `total != subtotal + tax` decodes). Verify totals, idempotency keys and numbering
after decoding, and authenticate the transport (`docs/SECURITY.md` residual table,
`docs/LIMITS.md` §12).

## Wave 29 review (store loaders)

Audited `weregild.store` parsers against crafted files (`load_invoice`, `load_book`,
`load_events`, `load_audit`, `load_anchor`):
- every declared count (`LINES`, `JOURNAL`, `COUNT`) is checked against `rows.len()` (or
  `remaining / 2` for the audit section) **before** `Vec.with_capacity`, so a claimed count
  cannot force a large allocation; document (16 MiB), line (128 KiB) and field (64 KiB) caps
  apply before splitting; the anchor file caps at 512 bytes.
- `parse_events_section` checks `count > rows.len()` and the exact row count before
  allocating; the audit section bounds `2 * count` by the remaining rows.
- `load_book` now refuses `SEQ = u64::MAX` (through `InvoiceBook.from_parts`, wave 25):
  regression test `store book adversarial seq at u64 max fails Malformed` (WER-22, WER-26)
  also pins that `u64::MAX - 1` loads with the same sequence.
