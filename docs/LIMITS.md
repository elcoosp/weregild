# weregild — limitations

Honest, complete list of what weregild does **not** guarantee, what it assumes, and where
the integrator must own the rest. The promises themselves are in `inv.toml` (indexed in
`CLAIMS.md`); the realised proof holes are in `PROOF_HOLES.md`; the threat model residual
risks are in `docs/SECURITY.md`. This document gathers them in one place so they cannot be
mistaken for library guarantees.

Scope reminder: weregild is a billing and invoicing **library** plus a set of explicit edges
(`weregild.pdf`, `weregild.billing`, `weregild.store`, `weregild.cli`, `weregild.gates`,
`weregild.fuzz`). The pure library has `caps: []`, no I/O, no network, no authentication.
It is not a payment service provider and not a database.

## 1. T4 residue: external oracles and third-party data

- **glotte locale data (WER-21, T4, status `stated`).** `weregild.format.format_money`
  delegates currency formatting to `glotte` v0.9.1; the CLDR-derived number data is a
  third-party conformance oracle, not something weregild proves. The registry records the
  T4 justification: pin the version, golden-test its output, and keep the exact fallback
  (`Money.format` for an unparseable locale tag). The rationale is in `inv.toml` under
  `WER-21`.
- **`pkg/pdf` validator (WER-16, H-03).** The PDF writer itself is from scratch;
  `pkg/pdf` is used only in tests to parse, validate and extract text from the emitted
  bytes. "Validates through `pkg/pdf`" therefore means "agrees with that validator"; the
  validator's own correctness is a T4 assumption, not a proved fact.
- **External Python-decimal differential oracle (52,116 entries, 0 failures).**
  `fixtures/goldens.json` / `docs/ORACLE.md` compare the kernels against an independent
  Python `decimal` + `Fraction` implementation on a bounded grid. It searches for
  counterexamples; it does not prove any invariant and cannot see inputs outside its grid.
- **Coag campaign (9 targets, two-seed soak 294,912 executions, 0 failures).** Seeded,
  bounded search (`proof/coag_campaign.json`, latest run 147,456 executions at 16,384 per
  target). Regression net, not proof.
- **Paper lemmas (`docs/LEMMAS.md`).** Not machine-checked. The machine-checked subset is
  the SMT set under `proof/smt/`.

## 2. Dependency axioms

Everything below rests on a dependency or toolchain assumption (see `PROOF_HOLES.md`):

- **`pkg/decimal` exactness (H-01).** `decimal.Decimal` is assumed to be exact 96-bit
  base-10 arithmetic with the documented rounding modes, and `caps: []`, no FFI, no
  `unsafe`. It is referenced, not re-proved. The kernels are differentially checked against
  `weregild.model` and the Python oracle, which mitigates but does not eliminate this
  assumption. Scale is bounded at 28 (`InvalidScale` on over-wide values).
- **SHA-256 collision resistance (H-02, H-06).** The audit chain and Merkle tree use
  `pkg/merkle` (and, transitively, `std.crypto`, both pre-alpha and unaudited). The chain
  logic is verified, the hash primitive is assumed.
- **Toolchain pin (H-10).** Results are for Blood `0.0.29` and the exact `package.lock`
  pins; the compiler and its std packages are assumed to behave as the checked artifacts.
- **`aorte` (H-05), `std.json`, `std.sys.Fs`, `glotte` internals.** Edge dependencies are
  used as documented; their internals are not audited.
- **Scale/marker bound (H-07).** `Currency.minor_units() <= 28` and a `Currency` type is
  trusted caller code; custom markers are not supported by the built-in goldens.

## 3. SMT model-to-kernel refinement

The SMT-LIB2 files (`proof/smt/*.smt2`, 40 files / 269 checks, all `unsat` under Z3
`5.5.0 - 64 bit`) prove statements about **manual integer encodings** of the kernel logic
(transition tables, journal rules, hash structure, rounding/allocation, wire shape), not
about the Blood code itself. The model-to-kernel link is the T2 differential/FSM/exhaustive
artifacts plus the `PROOF_HOLES.md` assumptions (H-01, H-02, H-06, H-07, H-10). Additional
caveats stated in `docs/SMT_PROOFS.md`:

- Proofs are over unbounded `Z`, not 64-bit bitvectors; overflow is handled by WER-09
  (`std.Overflow`) rather than being modelled.
- WER-11's `gross >= net` holds for `net >= 0, bps >= 0`.
- WER-08 is integer-level only (no string theory).
- WER-16 is the structural xref/prefix-sum core only; byte-level validation stays the
  `pkg/pdf` oracle.
- WER-22 format injectivity is bounded to `0..12`; the increasing/gap-free claims are
  unbounded.
- WER-24's saturating-literal behaviour is stated for the valid cycle domain.
- WER-04 models the documented abstract guards, not real `Vec` length or `str` emptiness,
  and does not model `InvoiceBook.apply`'s idempotency journal (that is WER-02).
- WER-36 (`proof/smt/wer36_refund_bound.smt2`, 4 obligations) models one refunded settlement
  (`paid' = paid - amount`, `outstanding' = gross - paid'`) under the refund preconditions:
  conservation, `0 <= paid' <= gross`, strict decrease of paid, and no valid post-state for
  an over-refund. It abstracts the rest of the prior journal and the `i64` bound.
- WER-37 (`proof/smt/wer37_converted_cascade.smt2`, 5 obligations) models the converted
  settlement cascade for two symbolic invoices, two converted payments and a symbolic
  reference order: total applied bounded by the converted sum, per-invoice paid in
  `[0, gross]`, leftover exactly `sum(P) - sum(paid)` and non-negative, a zero/negative
  converted payment credits nothing, and no rounding residue. It abstracts the currency
  table and the conversion into the converted integer input.
- WER-40 (`proof/smt/wer40_aging_bound.smt2`, 6 obligations) models three symbolic items
  and the five fixed buckets: bucket sums equal `total_minor`, each bucket holds exactly
  its assigned items' outstandings, an item's outstanding is non-negative, the bucket
  thresholds partition the integers, and `90+` means at least 91 days past due. It fixes
  the item count at three and abstracts the ISO date parsing into an integer day count.
- WER-28 (`proof/smt/wer28_anchor.smt2`, 10 obligations) models the mac as an injective
  datatype constructor `(mac key root size)`; SHA-256 collision resistance and key secrecy
  remain the H-02 external assumption, and the model proves the verification rule, not
  the Blood implementation. The registry row is still T2/`stated`; its hashed artifact
  `proof/wer28_anchor.json` and T3 promotion have not landed yet.

## 4. Store durability: synced file and directory, no multi-file transaction

`weregild.store` writes through a private `durable_write` that delegates to
`std.sys.Fs.write_durable` with `std.os.SyncMode.Stable`: it creates an exclusive sibling
temp file, writes every byte, syncs the file (`fsync` on Linux, `F_FULLFSYNC` on macOS),
closes it, renames it over the target, and syncs the containing directory
(`std.sys.Fs.sync_dir_os`). That gives **rename atomicity** and **file durability**: a
reader sees either the old file or the new file, never a torn one, and no temp file
survives a successful save (WER-26). What a crash can still lose: a crash before the file
sync loses the new bytes but leaves the old file intact; a crash after the rename and
before the directory sync can lose the new directory entry on some filesystems (the file
sync has completed, so the old file is still there); a directory-sync failure after the
rename reports `std.sys.IoError` and leaves the new file in place. It is still not a
multi-file transaction, there is no lock between concurrent plain writers (last rename
wins), and `save_*` does not retry a failed directory sync.

## 5. In-memory only: no database or server

`AuditLog`, `InvoiceBook` and `UsageLedger` live in process memory. `weregild.store`
persists whole local files for invoices, books, events and audit sections, and
`weregild.wire` encodes/decodes books, so **idempotency persistence is available**: the
sequence counter and idempotency journal can be persisted and restored across restarts
(`store.save_book`/`load_book`, `wire.encode_book`/`decode_book`). There is still no database, no multi-file transaction,
no query or streaming API, and no network service; a restart without a persisted book
forgets its keys. The embedder owns recovery and any durable transactional boundary.

## 6. Audit anchoring: keyed digest, no signatures yet (`charnel` not published)

The audit chain itself is an **unkeyed** SHA-256 hash chain over `pkg/merkle`: anyone who
can rewrite the whole stored log can recompute a self-consistent chain. **Rollback and
full-rewrite tampering now require an external anchor, and the anchor is available**
(WER-28, `weregild.anchor`): `anchor_from_log(log, key)` binds the Merkle root, the entry
count and a domain-separated keyed digest of both; `Anchor.verify(anchor, log, key)` fails
for a rolled-back shorter prefix, an extension, or a same-length rewrite.
`store.save_anchor` / `store.load_anchor` persist the anchor atomically in a bounded
four-line `WEREGILD-ANCHOR<TAB>1` file.

Limits of the anchor:

- **Keyed digest, not HMAC.** `charnel` signing keys are unpublished, so the mac is
  `hash_leaf("weregild-anchor-v1" || key || head || size_le)` through `pkg/merkle`
  SHA-256, not a standardized MAC. Its unforgeability rests on SHA-256 collision
  resistance (H-02/H-06) and caller key secrecy — a T4 assumption recorded in
  `proof/wer05_anchor.json` and `PROOF_HOLES.md` terms. Per-entry signatures, trusted
  timestamps and HMAC/`charnel` signing are not provided.
- **Key handling is the caller's.** The key is a caller-supplied `[u8]`; weregild never
  stores, derives, logs or exports it, and an empty key is refused (`std.Malformed`).
  Use a random key of at least 32 bytes from your secret store, keep it out of the
  anchor/log files, and rotate by re-anchoring.
- **The anchor must live outside the attacker's write scope.** An attacker who can
  replace both the log file and the anchor file with an older consistent pair replays
  that old state; the key prevents forging a new anchor, not rolling back the pair.
- **Structure-only load.** `load_anchor` rejects malformed files as `std.Malformed` but
  does not know the key: a valid-hex tampered mac loads and only `Anchor.verify` returns
  `false`. Always verify after loading and treat `false` as a tamper alarm.
- **No timestamp and no coverage of other store files.** The anchor proves consistency
  with a head the caller recorded earlier, not when the log was written; it covers the
  audit log only, not invoice/book/event store files.

## 7. Volume pricing is not monotonic in general

With **volume** tier pricing, a larger quantity can cost **less** when the unit price drops
at a tier boundary (e.g. cap 10 at 1.00, cap 20 at 0.01). The SMT monotonicity result for
volume mode therefore assumes non-decreasing unit prices (`p1 <= p2`). Graduated pricing is
monotone for all non-negative prices. Consumers relying on non-decreasing bills must enforce
non-decreasing volume prices themselves.

## 8. PDF output limits (built-in Type1 font)

- The writer uses the built-in **Type1 Helvetica** font only; it renders Latin-1/WinAnsi
  glyphs. Non-Latin text is written structurally and passes `pkg/pdf` round-trip but renders
  as missing glyphs in viewers (H-08).
- No encryption, no digital signature, no PDF/A.
- No page overflow handling: very long lines or too many lines overlap/clip within the
  fixed layout; keep descriptions short and ASCII-safe.
- The VAT breakdown block on the PDF's final page takes a pagination slot per rate, so a
  32-line invoice with several rates flows onto a second page instead of overprinting. A
  hand-built `InvoiceDoc` carrying more than `ROWS_PER_PAGE - 1` VAT rows has the extra
  rows dropped (`weregild.billing` never emits more than the handful of EU rates).
- Escaping prevents literal-string breakout (`\`, `(`, `)`, newline, CR, tab), but PDFs are
  not authenticated documents; authenticate via the audit trail or your service.

## 9. Static VAT and FX snapshots (dated)

- **VAT** is a compile-time December 2026 snapshot for the EU-27: one standard/reduced rate
  per member state; second reduced rates and special schemes are not represented. A category
  with no rate in a member state fails `weregild.vat.NoSuchRate` rather than charging 0%.
- **FX** rates are compile-time decimal literals labelled `REFERENCE_DATE = "2026-12-24"`,
  covering 14 currencies; `FxTable.from_date` can relabel the same rates with any date.
- **One currency code table, and the bundled FX table is the narrower set.** The accepted ISO
  4217 code set is `weregild.currency.known_code` (backed by `minor_units_of`, which reads
  each marker's `minor_units`); statement decoding and the CLI use it instead of local
  lists. The CLI `fx` command and any conversion with `FxTable.reference()` accept only the
  14 codes of the bundled reference table (`weregild.fx.FxTable.lookup`), so a marker code
  outside it (for example `AUD`) is refused as an unknown currency code. A caller-supplied
  table (`weregild.fx.FxTable.custom(date, rates)`) lifts that: it carries up to
  `MAX_CUSTOM_RATES` (64) rates of its own — three ASCII capital letters per code, positive
  `per_eur`, distinct codes — and every function that takes an `FxTable` (`to_target`,
  `to_eur`, `eur_to`, `settle_converted`, `settle_converted_dated`,
  `settle_fees`-family paths through them) then converts by those rates. The bundled rates
  themselves are still one snapshot: a multi-date series is the caller supplying one table
  per date. There is no rate feed, no triangulation beyond the EUR cross and no crypto
  assets.
- Treat both as of their snapshot date and refresh/legally review them before real billing.
  Record the table date you actually used.

## 10. Concurrency control: locked writers, stale-lock TTL

Mutable values (`mut InvoiceBook`, `mut UsageLedger`, `mut AuditLog`) are not synchronised.
Store writes are serialised by the single-writer lock: each document writer has a
`save_<thing>_locked` variant (`save_invoice_locked`, `save_book_locked`,
`save_credit_ledger_locked`, `save_events_locked`, `save_audit_locked`,
`append_audit_locked`, `save_invoice_with_audit_locked`, `save_anchor_locked`,
`save_reconciliation_locked`, `save_refund_journal_locked`, `save_settled_journal_locked`, `save_statement_locked`) that acquires `<path>.lock` with an exclusive create (a held
lock fails `std.Malformed` without touching the document), runs the plain writer, and
releases the lock on success and failure so a failed save never leaves it held. The plain
`save_*` writers remain advisory. A stale lock left by a crashed writer is handled by
`store.acquire_lock_ttl(path, ttl_ms)`, which records the creation wall time in the lock
file and steals a lock whose recorded age exceeds `ttl_ms`; a lock without a readable
creation timestamp (plain `acquire_lock`) is never stolen and stays the caller's to clear.
The TTL steal is a read/remove/exclusive-create sequence, not an atomic compare-and-swap, so
two writers that both decide a lock is stale at the same moment can both end up holding it:
`acquire_lock_ttl` is a crash-recovery path, and the plain `acquire_lock` is the strict one.

The strict path is the kernel-held OS advisory lock: `store.lock_exclusive(path)` opens or
creates `<path>.oslock` and takes a non-blocking exclusive `flock`
(`FlockMode.ExclusiveNonBlocking`), failing `std.Malformed` while another holder holds it;
`store.unlock_exclusive(guard)` releases it. The kernel releases the lock when the
descriptor closes, including on process death, so there is no stale-lock problem to steal
and no TTL. `<path>.oslock` is a separate sidecar from the `<path>.lock` existence lock:
the two are independent (a held existence lock does not block `lock_exclusive`, and the
OS lock does not make `lock_is_held` true), and the OS lock file is left on disk. The
existing `acquire_lock`/`release_lock`/`acquire_lock_ttl` file lock remains the advisory
portable path (it also works over filesystems where `flock` is unavailable, and its
holder token is visible on disk). Mutual exclusion covers cooperating writers: readers
are lock-free and see complete old-or-new files, and two callers using only plain
`save_*` can still interleave a number series and last rename wins.

## 11. Locale data: limited locales

`format_money` delegates to glotte v0.9.1. Only the 15 locale rows bundled with glotte are
golden-tested (`en`, `fr`, `ar`, `ja`, `ru`, `de`, `es`, `it`, `pt`, `zh`, `ko`, `hi`, `pl`,
`tr`, `id`); other locales resolve to glotte's root row or fall back to `Money.format`.
There is no locale customisation hook, no accounting parentheses and no locale currency
display names; format uses ISO codes, not symbols. Formatting is not locale-aware for
anything beyond currency (no plural rules, no date formatting). Custom currencies with
`minor_units > 4` do not format correctly through the glotte fraction cap.

## 12. Wire JSON: 4 MiB decode cap, unauthenticated, schema version 1 on every document

- Every public decoder rejects inputs larger than `weregild.wire.MAX_DECODE_BYTES`
  (4 MiB = 4,194,304 bytes) with `std.Malformed`.
- `encode_*` is **uncapped**: a caller can encode a document that `decode_*` will refuse.
  Split or stream documents over 4 MiB at the application boundary.
- Every wire document carries a top-level `"schema":1` integer as its **first** key
  (`encode_money`, `encode_line_item`, `encode_totals`, `encode_invoice`, `encode_book`,
  `encode_credit_note`, `encode_credit_ledger`, `encode_usage_event`,
  `encode_audit_entry`, `encode_aging_report`, `encode_reconciliation`,
  `encode_settled_journal`, `encode_statement`), and every decoder requires it: a document
  without the field that would otherwise decode, a non-integer schema (a string `"1"`
  included) and any unknown version (`0`, `-1`, `2`, ...) fail `std.Malformed`. Embedded
  documents (an invoice in a book, a credit note in a ledger, a line item or money in a
  larger record) carry and require their own schema field. This is a **breaking wire
  change**: documents written before the field existed are now refused, so re-encode them
  through the current encoders rather than feeding them to the decoders.
- Wire JSON is syntactic, not authenticated or encrypted; it carries no signature/MAC even
  with the schema version, so an encoded document can be edited to any valid value of the
  same type. The version only pins the field set and order, not integrity or provenance.
- The codecs validate currency, status, scale and types strictly (`deny_unknown_fields`,
  sub-minor digits refused, no silent rounding), but business invariants (idempotency keys,
  totals) must be checked after decoding.

## 13. Store size caps

The store format bounds a saved document at 16 MiB (`MAX_DOC_BYTES`), a line at 128 KiB
(`MAX_LINE_BYTES`) and an escaped text field at 64 KiB (`MAX_FIELD_BYTES`); declared counts
are range-checked before arithmetic. The builders refuse a document the loader would refuse.
Caveat: `load_*` calls `read_text` and buffers the whole file **before** the 16 MiB check, so
a multi-gigabyte file still allocates in memory — check file metadata at the embedding edge
if files are untrusted. The store format is deterministic line-based UTF-8; decimals are
exact decimal text.

## 14. The CLI is stateless

`weregild.cli` (`version`, `tax`, `fx`, `invoice`) is a one-shot local tool: each invocation
reads its arguments and prints a result; nothing is persisted except the PDF written by
`invoice --out PATH`. There is no configuration store, no session, no daemon, no request
journal. Diagnostics sanitise echoed arguments (control characters become `?`, 64-char cap)
and exit `1` on input errors; aorte usage/parse failures exit `2`; an unwritable `--out`
path exits `1` with no diagnostic line. `--number` and `--total` are unvalidated free text
written into the sample PDF (escaped). Run it as a trusted local tool with trusted
arguments; prefer the library for automation.

## 15. No multi-tenant isolation or authentication

weregild has no caller authentication, authorisation, TLS, tenancy partitioning, quota or
rate limiting. Usage ledgers scan linearly and ids/metrics are unbounded strings. Amounts,
payloads and PDFs are not encrypted. Keep authentication, transport security, tenant
separation, storage and key management in the embedding service; never expose the CLI or
library directly to untrusted users. Card data/PCI, payment capture, tax advice, legal
retention and secret handling are out of scope (`docs/SECURITY.md`).

## 16. Accounting gaps

- **Allocation conservation proof is fixed-size**: `WER-07` is proven with z3 for n = 2..9
  shares plus exhaustive small domains (n = 5..9 use an equivalent linear rank key and the
  entailed `W·L = Σ r_i` identity; see `docs/SMT_PROOFS.md` §12). There is still no
  arbitrary-`n` (parametric) proof of `Money.allocate`: the registry is a per-n family, and
  n ≥ 10 is not encoded. An earlier n = 8 encoding without the rank key was not decided by
  z3 5.5.0 within 240 s; with the rank key n = 8 decides in ≈41 s and n = 9 in ≈118 s
  (measured on a shared host, so wall times are indicative, not a performance claim).
- **Locale-aware amount parsing normalises a fixed digit and separator set**:
  `format.parse_money` inverts the numeric form `format_money` produces — the decimal
  separator and Latin vs Indian grouping style are probed from glotte, the decimal digits
  of the Arabic-Indic (U+0660..U+0669), Extended Arabic-Indic (U+06F0..U+06F9), Devanagari
  (U+0966..U+096F) and fullwidth (U+FF10..U+FF19) numbering systems normalise to ASCII, and
  one leading or trailing ISO code or currency symbol is stripped. glotte's bundled data
  formats only Latin and Arabic-Indic digits, so Devanagari and fullwidth are accepted but
  never emitted, and it formats `de-CH` with the `de-DE` separators (`1.234,56`), so
  Swiss apostrophe grouping is accepted as input but never produced by `format_money`.
  Each amount may use one grouping separator kind only.
- **CSV ingest covers two fixed column sets and there is no general ledger**:
  `reconcile.parse_payments` (payments) and `reconcile.parse_aging_items` (ageing rows,
  `invoice,due_date,gross,paid`) share the same dialect rules — sniffed comma/semicolon/tab
  separator, RFC 4180 quotes, header columns in any order. The ageing function is also what the
  `weregild aging` and `weregild statement` CLI commands read, so both accept the same
  dialects; the CLI re-reads a refused extract the plain comma way only to name the
  diagnostic. `reconcile.parse_payments`
  reads three-column `date,amount,reference` rows — the separator is sniffed among comma,
  semicolon and tab, a field may be RFC 4180 double-quoted (`""` for a literal quote), and a
  header row naming the three columns in any order maps them, so a semicolon export with
  comma decimals reads under its locale. What it still does not do: no other column set, no
  multi-line quoted fields, no currency column (the currency is the type parameter), no
  bank dialect beyond those three separators, and it is not a statement format for every
  bank. `reconcile` matches a payment
  to an Issued invoice by exact reference-and-gross, then by a unique gross; `settle` is the
  partial-payment path (reference first, then a cascade across the Issued invoices in input
  order, leftover reported as unapplied; an `Issued` invoice with a non-positive gross is
  skipped and a non-positive payment is refused). `settle_converted` converts payments in
  another currency through the single-rounding EUR cross of the bundled FX table
  (`WER-37`) and requires both currency codes to be in that table, even when the payment is
  already in the invoice currency; `settle_converted_dated` picks the table whose `FxTable.date`
  equals each payment's own date (exact match; the bundled rates are the same for every date, so
  no distinct historical rate curve is provided, a payment date with no table is refused and
  duplicate table dates are refused); `settle_converted_as_of` instead picks, per payment, the
newest table dated on or before the payment's own date (`FxTable.as_of`), refusing only a
payment older than every table, so a caller's own date series needs no exact-date match. Both selections compare the date
labels bytewise as strings: a table or query date that is not `YYYY-MM-DD` (which neither
`FxTable.from_date` nor `FxTable.custom` validates) is ordered by those bytes, not refused.
`refund_recorded` reverses a settled amount and appends a
  `RefundRecord` with a validated reason (non-empty trimmed, at most 200 bytes, no control
  bytes) and a real ISO date, re-validating the whole journal; the journal (settlements plus
  refund records) persists through `store.save_refund_journal` / `load_refund_journal`
  (`@refunds` section), whose loader re-validates every settlement and refund record (valid
  ISO date, positive amount, non-empty invoice, valid reason, outstanding = gross - paid,
  no duplicate settlement invoice number, integer unapplied >= 0) and refuses a corrupt or
  truncated file; payment fees are deducted at settlement by
  `settle_with_fee`, and `settle_scheduled` bundles a fee schedule of basis points plus a
  flat floor (the larger of the two is deducted per payment); `settle_fees` applies the same
  schedule and records the fee per settlement in a `SettledJournal` (a payment's fee is
  split penny-exact across the settlements it was applied to, an unapplied payment records
  nothing, and only settlements with a positive fee have a record), which persists through
  `store.save_settled_journal` / `load_settled_journal` (`@settled` section); the
  settlement journal alone persists
  through `store.save_reconciliation` / `load_reconciliation` (`@recon` section) and
  `reconcile.resume` carries it into the next run. Budget envelopes, lock dates and SQL over
  postings are not provided.

## Not claimed

Anything not listed in `inv.toml` (and not evidenced by a gate or artifact in `CLAIMS.md`)
is not a weregild guarantee. In particular: no production-grade cryptographic commitment
(pre-alpha crypto dependency), no guarantee that `pkg/pdf`, `glotte`, `aorte` or the Blood
std packages are internally correct, and no end-to-end verification beyond the stated
tier/refinement assumptions.

## Wave 47 — wire encoder can emit a book its decoder refuses

`InvoiceBook.next_number` fails `std.Overflow` once the counter reaches `u64::MAX`, and
`weregild.store.save_book` refuses to write a book whose counter is `u64::MAX` (its loader
refuses that state). `weregild.wire.encode_book` is infallible, so a book advanced to
`u64::MAX` through `from_parts(u64::MAX - 1, ..)` plus one `next_number` still encodes, and
`decode_book` then rejects that payload as `std.Malformed`. The state requires a counter seeded
at `u64::MAX - 1`; it is safe (no trap) and recorded here rather than widened into a wire-format
change.

## Wave 48 — FX conversion near the decimal ceiling

`fx.to_target` computes `amount * to.per_eur / from.per_eur` exactly, so an amount within a few
percent of the 96-bit decimal maximum converting into a stronger currency (for example the
largest JPY amount into USD) overflows the intermediate product and fails `std.Overflow`, even
when the final converted value would fit. Boundary-only: amounts whose scaled product fits are
converted and rounded once as specified (WER-14).

## Wave 49 — reference model saturates at integer extremes

The reference model (`weregild.model`) is a slow integer oracle, not a public billing surface. Its
cycle-day, cycle-overlap, line-sum and window-sum helpers now use saturating `i64` arithmetic and
its tier raters use saturating multiply with the shorter of `prices`/`caps` as the loop bound, so
they stay total at `i64::MIN`/`i64::MAX` instead of trapping; `parse_rate` refuses an over-long
mantissa or fraction with `std.Malformed`, and `ref_fx_convert` refuses scale sums above 100
with `std.Overflow` before narrowing into a `u8`. On inputs inside the library's own range the results are
unchanged (the differential tests still pass).

## Wave 80 — ageing is a snapshot, not a collections ledger

`weregild.aging` (`WER-40`) is a pure report over caller-supplied due dates and exact minor-unit
amounts. It computes no interest or late fees, and keeps no dunning or notification state; wave
85 adds `add_days` and `due_date`, so the caller may derive an invoice's `due_date` from net terms
in days instead of supplying it directly, but interest and dunning remain absent. The
bucket labels are fixed and conventional: `1-30` covers 1..30 days past due, and `90+` covers 91
or more days past due (day 90 itself falls in `61-90`). Duplicate `invoice_number` values are
refused `std.Malformed` (one invoice ages once), and the bucket sums use checked
integer arithmetic, so outstanding totals that add up past `i64::MAX` fail instead of wrapping.

## Wave 83 — the customer statement is a rendering, not a collections process

`weregild.billing.statement_doc` / `render_statement` / `statement_text` and the `weregild
statement` command are a rendering of the given settlement journal and ageing report as of
one `as_of` date: one row per settlement (gross, paid, outstanding), the ageing buckets and
the unreconciled amount, with free-text fields escaped for the PDF text layer (customer
1..200 bytes, invoice number 1..64 bytes, bucket label 1..32 bytes, no control characters).
It computes no dunning, no interest or late fees, no due dates and no reminder schedule, and
it does check that the two inputs agree on the balance: the settlements' outstanding sum
must equal the ageing report's `total_minor`, and a mismatch fails `std.Malformed`
(invoice-number-level agreement is still the caller's to keep — the ageing report carries
totals, not a per-invoice ledger). A report whose buckets do not sum to its `total_minor` is refused
`std.Malformed`.

## Wave 89 — the settlement statement reads the journal as given

`weregild.billing.settlement_statement_text` and the `weregild settlement` command render
the journal's `Settlement` rows and `FeeRecord` rows as text: the fee column is the fee
recorded for that invoice, `0.00` when the settlement has no `FeeRecord`, and the
`Totals:` line sums gross, paid, outstanding and fees over the settlements (the running
totals saturate at the `i64` bounds rather than trapping). It is EUR only, it does not
re-derive the fee from a rate or check it against the payments, it prints the invoice
numbers verbatim (the loader already refuses control bytes and tabs) and it has no
customer, date or ageing sections — the customer statement (`WER-34`, `WER-40`) carries
those from an ageing CSV instead. The statement is a rendering, not a reconciliation.

## Wave 105 — UBL 2.1 import reads one profile, and refuses the rest

`weregild.einvoice.parse_ubl` / `parse_ubl_credit_note` read the document shape
`to_ubl` / `to_ubl_credit_note` write — the EN 16931 core subset this library emits —
and nothing else. A document from another publisher that carries `cbc:Note`,
`cac:AllowanceCharge`, `cac:PaymentMeans`, a second tax category (`Z`, `E`, `AE`), a
custom `cac:PartyIdentification`, a nested `cac:Party` breakdown beyond the three fields
read here, or any element outside the mapped name set is refused with
`UblError.UnsupportedElement` rather than imported with that content dropped. There is no
XML parser with DTD support: a DOCTYPE, a CDATA section, a processing instruction inside
the body and any entity other than the five predefined ones (a numeric character
reference included) fail `UblError.BadXml` / `UblError.UnsupportedEntity`. Documents are
capped at 4 MiB, 100000 elements and 16 levels of nesting. An element the model reads
once (the document id, the issue date, the currency code, the tax total, a party field, a
line's quantity, price, category or net) may appear only once: a second one fails
`UblError.DuplicateElement` rather than the first being read and the rest dropped. The importer reads the
monetary totals as a consistency check on the lines, not as the source of truth: the
returned invoice recomputes its totals from its lines, and a declared amount that
disagrees fails `UblError.AmountMismatch`. A document with no line fails `NoLines` — an
empty invoice cannot be represented. The currency is the caller's: the importer never
constructs a currency from the document's `cbc:DocumentCurrencyCode`, it checks that the
code equals the currency passed in (the same rule as the store loaders). The parties are
returned (`ImportedInvoice.seller` / `.buyer`), not stored on the `Invoice`; a buyer or
seller that carries the same name and VAT id but a different address loses the address.
