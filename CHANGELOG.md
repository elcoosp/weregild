# Changelog

All notable changes to weregild are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- **UBL 2.1 import** (`WER-41`): `weregild.einvoice.parse_ubl` reads a UBL 2.1 `Invoice`
  back into an issued `weregild.invoice.Invoice` plus its supplier, customer and issue
  date (`ImportedInvoice`), and `parse_ubl_credit_note` does the same for a `CreditNote`
  (`ImportedCreditNote`), so the export round-trips. Amounts, VAT breakdown rows and the
  VAT rate texts are checked against the exact line arithmetic; anything the model cannot
  carry — a foreign root or currency, malformed markup, an element outside the mapped
  subset, a non-`S` tax category, an unknown entity, a missing party or line field, a bad
  quantity, amount, tax rate or date, a document with no lines — fails a declared
  `UblError` instead of being silently dropped.
- **`weregild einvoice-import --file PATH [--json] [--out PATH]`**: reads a UBL 2.1
  `Invoice` or `CreditNote` document and prints a one-line summary (id, date, currency,
  line count, totals, both parties) or, with `--json`, the weregild wire document; every
  refusal is an `einvoice-import error:` line on stderr with exit 1.
- **`einvoice-import --save PATH`**: writes the imported invoice straight into a
  `weregild.store` invoice file (`save_invoice`), so a counterparty's UBL document becomes a
  persisted invoice the library's loaders read back; a credit note and an unwritable path
  are refused with an `einvoice-import error:` line.
- **`weregild store-save-invoice --ubl PATH --out PATH`** and **`weregild
  store-show-invoice --file PATH [--json] [--out PATH]`**: the persisted invoice now has a
  CLI writer over the UBL importer and a reader over `weregild.store.load_invoice`, printing
  the id, status, currency, line count and exact totals (or the wire JSON).
- **Credit-note persistence**: `weregild.store.save_credit_note` / `load_credit_note` write
  and read a `@note` section (number, credited invoice number, status, lines), with
  `weregild store-save-credit-note` and `weregild store-show-credit-note` over them.
- **`weregild store-import-invoice --ubl PATH --book PATH`**: adopts an imported UBL
  invoice as the current invoice of a store book, keeping an existing book's number
  sequence counter and applied-key journal (`InvoiceBook.rebind`) or starting a fresh one.
- **`weregild audit-verify --file PATH`**: re-derives a stored audit chain from its payloads
  (`weregild.store.load_audit_checked`) and prints the entry count, the payload count and the
  head hash, refusing a tampered chain with exit 1.
- **`weregild usage-rate --events PATH [--metric M] [--tiers SPEC] [--mode graduated|volume] [--from T] [--to T]`**:
  the usage-rating surface (`weregild.usage`, `weregild.wire`) reaches the CLI — one wire
  usage event per line is ingested into a `UsageLedger` (duplicates counted, a conflicting
  id refused) and the metric is rated over the window against a `up_to:price` tier table.
- **`weregild usage-invoice --events PATH [--metric M] [--tiers SPEC] [--mode graduated|volume] [--number N] [--customer NAME] [--from T] [--to T] [--out PATH]`**:
  the rated usage charge becomes the usage line of an invoice issued through
  `weregild.billing.run` (French domestic customer, standard VAT), printed as number, events,
  quantity, charge, subtotal, tax and total, and optionally saved as a store invoice file.
- **`weregild export-ubl --file PATH [--seller ...] [--buyer ...] [--date YYYY-MM-DD] [--out PATH]`**:
  the UBL 2.1 export path (`weregild.einvoice.to_ubl`) reaches the CLI — a store invoice file
  becomes an e-invoice XML document that `einvoice-import` reads back, closing the
  usage → invoice → store → UBL loop.
- **`weregild export-ubl-credit-note --file PATH [--seller ...] [--buyer ...] [--date YYYY-MM-DD] [--out PATH]`**:
  the UBL 2.1 CreditNote export (`weregild.einvoice.to_ubl_credit_note`) reaches the CLI — a
  store credit note file becomes a credit note XML document that `einvoice-import` reads back.
- **`weregild store-show-book --file PATH [--json] [--out PATH]`**: reads the store book file
  that `store-import-invoice --book` and the billing book writers produce — summary line
  (current invoice number, status, lines, subtotal/tax/total, sequence counter, applied key
  count) or its wire JSON, with `--out` writing the view to a file.
- **`audit-append` is lock-safe**: the read-modify-write runs under the store single-writer
  lock (`acquire_lock` on `<file>.lock`), so two concurrent appends no longer lose a payload —
  the loser exits 1 with `locked by another writer` and the chain is untouched; the lock is
  released on success and on failure.
- **Toolchain pin refresh**: `inv.toml`, `slo.toml`, `AGENTS.md` and all 39 `proof/tla_*.json`
  manifests now record the workspace pin (0.0.30); the `--doc-counts` gate fails when any of
  them drifts from `workspace.blood`.
- **`weregild audit-append --file PATH --payload TEXT`**: appends a payload to a store audit
  chain file (rebuilt into an `AuditLog` and rewritten through `weregild.store.append_audit`),
  printing the same entry/payload/head line as `audit-verify`; refuses a file that carries any
  section other than the audit chain rather than dropping it, and refuses a tampered chain.
- **Fix**: the UBL importer's entity unescaper split multi-byte UTF-8 characters byte by byte,
  so a party name such as `Böhme & Söhne` trapped the importer (`utf8_boundary`) — a regression
  the `export-ubl` roundtrip surfaced. It now copies each UTF-8 sequence whole.

## [0.1.1] - 2027-01-01

The second release, tagged `v0.1.1`: 246 commits after `v0.1.0` (waves 1–102), all landed
through a fresh blind reviewer, on the 53-step release gate. Everything in 0.1.0 is still
here; this release adds the following.

### Added

- **Wire documents carry a schema version** (`WER-15`): all twelve JSON codecs lead with
  `"schema":1` and every decoder refuses a missing, string, zero, negative or unknown
  version, nested documents included.
- **Bank-statement and ageing CSV ingest** (`WER-33`, `WER-40`): `parse_payments` and
  `parse_aging_items` sniff the field separator (comma, semicolon or tab), read RFC 4180
  quoted fields and map a header naming the columns in any order; the `weregild aging` and
  `weregild statement` CLI commands read through the same parser.
- **A caller-supplied FX rate table** (`WER-14`): `FxTable.custom(date, rates)` replaces
  the bundled snapshot for any currency and any dated series; `FxTable.as_of` and
  `settle_converted_as_of` pick the newest table dated on or before each payment.
- **EN 16931 e-invoice exports**: UBL 2.1 `Invoice` and `CreditNote` documents with a
  per-rate VAT breakdown (`cac:TaxSubtotal`) and the `S` tax category id; the invoice and
  credit-note PDFs print the same per-rate breakdown.
- **Receivables ageing** (`WER-40`) with age `due_date`/`days_past_due`, and a customer
  statement that refuses inputs whose settlement total disagrees with the ageing total.
- **Settlement depth**: payment-processor fees (`settle_with_fee`, `settle_scheduled`,
  `settle_fees` with a persisted `SettledJournal`), refunds with a persisted journal,
  credit notes over the wire (`WER-29`, `WER-30`), a settlement statement with the fee
  column.
- **Durable store hardening**: a single-writer existence lock, a TTL stale-lock path, a
  kernel `flock` lock (`WER-39`), and loaders that refuse corrupt or truncated files.
- **Evidence**: 922 tests, 40 invariants (32 z3-proven, 30 hashed artifacts, 40 SMT files
  / 269 checks), 41 TLA+ models in the gate, 226 public functions all mapped to an
  invariant, 232→265 allowlisted trap sites, 51 benchmark rows, 109 CLI adversarial cases.

### Fixed

- `InvoiceBook.next_number` overflow at the `u64` ceiling, store loader field bounds, a
  billing run that mutated the caller's book on failure, CLI FX single rounding, PDF
  layout overflow guards, the statement/ageing balance agreement, and several
  overflow-vs-trap defects found by blind review.

### Known limits (also in `docs/LIMITS.md`)

- The audit anchor is a **keyed digest, not a signature** (`charnel` is unpublished).
- The allocation conservation proof covers **n = 2..9** shares, not an arbitrary `n`.
- **VAT and FX are compile-time snapshots** (December 2026 / 2026-12-24); the FX table is
  replaceable through `FxTable.custom`, the VAT table is not.
- **No authentication, tenancy, TLS, database or server**: a library plus a stateless CLI
  over single-writer files; keep the trust boundary in the embedding service.
- **PDF output** uses a built-in Type1 Latin-1 font, is not PDF/A and is not signed.
- **No compliance certification**: the UBL/EN 16931 export and the PDF invoice have not
  been through a Peppol/ZUGFeRD validator or a legal or tax review.
- Benchmarks under a loaded host are not published as timings; instruction counts are the
  deterministic signal.

## [0.1.0] - 2026-12-28

The first release of weregild, the billing and invoicing library for the Blood language
(toolchain 0.0.25), tagged `v0.1.0` and hosted in the private `elcoosp/weregild` repository.

### Added

- **Money** (`weregild.money`): `Money<C>` over exact `decimal.Decimal` (never binary
  float), 27 ISO 4217 currency markers, minor-unit scale invariant (`WER-18`),
  compile-time currency separation (`WER-03`), exact parse/construction (`WER-06`,
  `WER-08`), checked overflow (`WER-09`), penny-exact largest-remainder `allocate`
  (`WER-07`), and additive algebra (`WER-27`).
- **VAT and tax** (`weregild.vat`, `weregild.tax`): compile-time EU-27 rate table,
  categories and treatments, `tax_on`, `tax_from_gross`, `breakdown`, and
  destination/OSS `apply` rules (`WER-11`).
- **Invoice** (`weregild.invoice`, `weregild.typed_invoice`): line net/tax/gross
  single rounding, penny-exact totals (`WER-01`), lifecycle state machine
  Draft/Issued/Paid/Void with absorbing terminal states (`WER-04`), idempotent
  `InvoiceBook` (`WER-02`), and sequential gap-free numbering (`WER-22`).
- **Subscription and proration** (`weregild.subscription`, `weregild.proration`):
  half-open cycles (`WER-24`), single-rounding day proration bounds (`WER-12`),
  mid-cycle plan changes, cancellation credits, and trial activation.
- **Usage** (`weregild.usage`): idempotent event ingestion with duplicate/conflict
  handling (`WER-13`), windowed totals, and graduated/volume tier rating (`WER-23`).
- **FX and formatting** (`weregild.fx`, `weregild.format`): dated ECB-style reference
  table, single-rounding EUR cross conversion with exact EUR identity (`WER-14`), and
  glotte v0.4.0 locale formatting with exact fallback (`WER-21`).
- **Audit** (`weregild.audit`): append-only hash chain over `pkg/merkle` SHA-256,
  tamper detection, Merkle root and inclusion proofs (`WER-05`).
- **Audit anchor** (`weregild.anchor`, `weregild.store`): external `Anchor` (Merkle
  head, entry count, domain-separated keyed SHA-256 digest) with `anchor_from_log`,
  `Anchor.verify`, `Anchor.matches`, `Anchor.inspect` and atomic `save_anchor` /
  `load_anchor` persistence, detecting rollback, extension and rewrite of a
  self-consistent log (`WER-28`; keyed digest, not HMAC).
- **Wire format** (`weregild.wire`): deterministic compact JSON codecs with exact
  decimal strings (`WER-15`).
- **PDF** (`weregild.pdf`): from-scratch PDF 1.7 writer with byte-accurate xref,
  escaping, deterministic output and multi-page layout (`WER-16`).
- **Billing orchestration** (`weregild.billing`): end-to-end invoice + audit + PDF run
  (`WER-19`).
- **Store** (`weregild.store`): atomic file persistence for invoices, usage events and
  the audit chain (`WER-26`).
- **CLI** (`weregild.cli`): aorte-based `version`, `tax`, `fx`, and `invoice` commands.
- **Gates** (`weregild.gates`): G0 no-float token scanner, INV-id gate (`WER-25`),
  API-coverage gate covering all 162 public functions of package `weregild`, and the
  WER-17 trap-audit gate (`--trap-audit`, 54 sites allowlisted).
- **Reference model** (`weregild.model`): slow, pure, empty-`needs` integer executable
  reference used as the exhaustive differential oracle.
- **Fuzzing** (`weregild.fuzz` plus in-package tape property tests): deterministic
  tape suite and eight-target coag campaign edge (32,768 executions at 4,096 per
  target, 0 failures).
- **Benchmarks** (`weregild.bench`): microbenchmarks for money, tax, invoice, usage,
  audit, fx, pdf, billing, wire and store with deterministic checksums and `slo.toml`
  budgets.

### Proof-first foundation

- **Semantics and registry**: `SPEC.md` frozen semantics, `inv.toml` with 28
  invariants (T0: 6, T2: 2, T3: 19, T4: 1) and a tier ratchet, and `PROOF_HOLES.md`
  listing dependency assumptions.
- **Evidence**: `proof/` artifacts with SHA-256 hashes, Z3 SMT-LIB2 proofs
  (`proof/smt/*.smt2`, `sh proof/smt/run.sh`, 24 files / 178 checks), external
  Python-decimal oracle fixture (`fixtures/goldens.json`, 52,116 entries,
  `docs/ORACLE.md`, `proof/oracle_diff.json`), paper lemmas (`docs/LEMMAS.md`,
  `proof/lemmas/`), trap audit (`docs/TRAP_AUDIT.md`), invariant-to-test map
  (`proof/INV_MAP.md`, 645 tests), API coverage (`proof/API_COVERAGE.md`, 162/162),
  and tier audit (`proof/TIER_AUDIT.md`).
- **Security hardening (Wave 13)**: wire decoders reject inputs over
  `weregild.wire.MAX_DECODE_BYTES` (4 MiB) with `std.Malformed`;
  `decode_audit_entry` declares `std.Malformed`; the durable store bounds documents
  at 16 MiB, lines at 128 KiB and text fields at 64 KiB and range-checks declared
  counts before arithmetic; CLI diagnostics sanitise echoed arguments and
  `invoice --out` writes atomically.
- **Release documentation**: `docs/RELEASE.md`, `docs/RELEASE_CHECKLIST.md`, and this
  changelog.
- **License**: MIT OR Apache-2.0 (`LICENSE-MIT`, `LICENSE-APACHE`).

### Wave 17

- **Claims index and honest limits**: `CLAIMS.md` rewritten as the authoritative index of
  the 27 invariants in `inv.toml` (id, statement, tier, status, artifact), the five gates
  (G0, INV-id, API-coverage, trap-audit, SMT) and the artifact counts (19 primary
  artifacts, 24 SMT files / 178 checks, 52,116 oracle entries, 8 coag targets); new
  `docs/LIMITS.md` records the T4 residue, dependency axioms, SMT model-to-kernel
  refinement, missing `fsync`, in-memory-only model, missing signing keys, volume pricing
  non-monotonicity, PDF Latin-1 font limits, static VAT/FX snapshots, no concurrency
  control, locale coverage, 4 MiB wire cap, store size caps, stateless CLI and lack of
  multi-tenant isolation.
- **Bench ledger currency**: fresh W17 clean run of `weregild.bench` (36 benchmarks;
  `bench/baseline.json` refreshed, `--compare` exit 0) appended to `bench/ledger.jsonl`.

### Wave 18

- **Persistence benchmarks**: new `weregild.bench/bench_persist.blood` with
  `bench_wire_encode_book`, `bench_wire_decode_book`, `bench_store_save_book` and
  `bench_store_load_book` over the new `wire.encode_book`/`decode_book` and
  `store.save_book`/`load_book` APIs (3-entry invoice journal; deterministic
  last-iteration return values). W18 baseline refreshed to 40 rows (`--samples 8`,
  `--compare` exit 0), appended to `bench/ledger.jsonl`, and four budgets added to
  `slo.toml` at `ceil(3 x median)` without lowering existing budgets.
- **Docs honesty**: `docs/PERF.md` records the W18 baseline and budgets; `docs/LIMITS.md`
  coag figure refreshed to nine targets / 36,864 executions and journal persistence is
  documented as available via store/wire rather than a missing capability.

### Wave 19

- **Release gate dry run**: `bash tools/ci.sh --db /tmp/wg-B3-db --with-bench --with-cli`
  exits 0 in 12 steps — 678 tests passed, 0 failed; G0 (51 files), INV-id (678 tests),
  API-coverage (162/162, 158 entries), trap-audit (53 sites) and SMT (24 files / 178
  checks) gates green; 40 benchmark rows compared with no checksum mismatch or regression;
  CLI adversarial table 33/33. Recorded in `docs/RELEASE_EVIDENCE.md` ("Wave 19 dry run").
- **W19 bench baseline refresh**: `bench/baseline.json` refreshed to 40 rows with the
  documented `--samples 8 --warmup-ms 50 --min-ms 50` flags because the W18 baseline
  predated the W18 store-save-bounds changes (`bench_store_load_book` checksum 0 -> 3;
  store save insts/heap lower before the bounds fix). `--compare` passes, and the W19 line
  is appended to `bench/ledger.jsonl`.
- **Coag soak campaign**: nine targets over two seeds (16,384 execs per target per seed;
  294,912 execs total, 0 failures); `proof/coag_campaign.json` and `docs/FUZZING.md`
  refreshed by lane B1.
- **Multi-currency tests**: 7 new tests in `weregild.billing/billing_currency_tests.blood`
  (USD/JPY/KWD billing runs, replay, IntraEuB2C JPY destination VAT) and
  `weregild.store/store_book_currency_tests.blood` (JPY/KWD book save/load/replay), taking
  the workspace count to 652.
- **Claims and limits refresh**: `CLAIMS.md` counts refreshed (678 tests, 162/162 API,
  53 trap sites, 51 G0 files, 24 SMT files, 9 coag targets, 40 benchmarks);
  `docs/LIMITS.md` restates that idempotency persistence is available via
  `store.save_book`/`load_book` and `wire.encode_book`/`decode_book`, and records the
  two-seed coag soak.

### Wave 20

- **External audit anchor (WER-28)**: new library module `weregild/anchor.blood` with
  `Anchor { head, size, mac }`, `anchor_from_log(log, key)`, `Anchor.verify(anchor, log,
  key)`, `Anchor.matches` and `Anchor.inspect`. The mac is a domain-separated keyed
  SHA-256 digest over `"weregild-anchor-v1" || key || head || size_le` through
  `pkg/merkle` (keyed digest, not HMAC; `charnel` keys remain unpublished). An anchor
  stored outside the log detects rollback to an older prefix, append extension and a
  same-length rewrite that leaves the chain internally consistent; empty keys fail
  `std.Malformed`, and a zero-entry log anchors to the zero digest at size 0.
- **Anchor persistence**: `weregild.store.save_anchor` / `load_anchor` write and read a
  bounded four-line `WEREGILD-ANCHOR<TAB>1` file (`HEAD`/`SIZE`/`MAC` rows, <= 512 bytes,
  lines <= 128 bytes) through `write_atomic`; wrong magic/version, wrong line count,
  oversized lines, non-hex or non-canonical digest hex and bad size text fail
  `std.Malformed`. A valid-hex tampered mac loads and only `Anchor.verify` rejects it.
  Sixteen new deterministic tests (`weregild/anchor_tests.blood` 10,
  `weregild.store/store_anchor_tests.blood` 6, all citing WER-05) and the
  `proof/wer05_anchor.json` evidence summary (77 checks, 0 failures).
- **Book/journal adversarial tests and bench stability note**: adversarial book/journal
  tests plus a bench stability note; API coverage gate measured at 162/162 public
  functions mapped (162 entries, 0 uncovered, 0 stale). Wave 20 is commit `b155131`.

### Wave 21

- **`inv.toml` WER-28 row**: registry now has 28 invariants (T0 6, T2 2, T3 19, T4 1;
  enforced 6, modeled 1, proven 19, stated 2). WER-28 is recorded at T2 / `stated` with
  target T3, gate G7, mechanism "domain-separated keyed SHA-256 digest + T2 tests + z3
  SMT-LIB2 model proof" and declared artifact `proof/wer28_anchor.json` (artifact hash
  empty; the artifact and T3 promotion are still pending). `proof/smt/wer28_anchor.smt2`
  adds 10 obligations (`sh proof/smt/run.sh`: 25 files, 188 checks, 0 failed) and
  `weregild.bench/bench_anchor.blood` adds anchor benchmarks.
- **Docs sync (lane D3)**: `docs/API.md` gains the `weregild.anchor` section (struct,
  signatures, keyed-digest note), `save_anchor`/`load_anchor`/`save_book`/`load_book`
  store rows and the 162-entry API table; `docs/SECURITY.md` gains the anchor threat-model
  entries, key handling and the Wave 20-21 review; `docs/LIMITS.md` §6 now records that
  an external anchor is available while the mac remains a keyed digest (not HMAC) until
  `charnel`; `docs/GOLDENS.md` gains the anchor golden table and refreshes gate/SMT
  counts; `CLAIMS.md` adds the WER-28 row and current counts (28 invariants, 678 tests,
  162/162 API, 54 trap sites, 25 SMT files / 188 checks); `proof/TIER_AUDIT.md` and
  `proof/API_COVERAGE.md` refreshed.

### Wave 22 (competitor brief)

- **Competitor benchmark (blood-money, GAIAP)**: read both competitor code bases and
  measured the money layer side by side (`docs/internal/COMPETITORS.md`). `blood-money` (17,666
  src lines, Blood 0.0.25) builds locally; its `num.blood` fast paths were benched from a
  scratch copy under `~/.capy/work/wg-competitors/bm-bench` (never in this repo). GAIAP is
  a Rattle/AnTT proof standard plus a Python oracle, not a Blood 0.0.25 program, so it is
  compared at the specification and assurance level only. Three benches added to
  `weregild.bench`: `bench_money_parse`, `bench_money_write`, `bench_money_chain_sum_1000`.
- **Canonical money writer into a byte buffer**: `Money.write(m, out)` appends the canonical
  text (`"EUR 12.34"`) to a `std.bytes.Bytes` for callers that build a report line or a PDF
  stream in place (the shape comes from blood-money's `Num.write(a, mut out, places, point,
  group)`). Test `money write appends the canonical text and agrees with format` (WER-18,
  WER-08); API coverage 163/163. A stack-buffer `Money.format` and a `wrap` scale fast path
  were tried and reverted: in a same-run A/B the format difference (245 vs 279 ns median)
  was inside this machine's noise, and the stack version added 10 trap-audit sites.

### Wave 23 (assurance hardening after the competitor brief)

- **Adversarial money-text tests**: `adv money write appends formattable text on a reused
  buffer for every scale` (WER-18, WER-08) checks the writer against stale buffer content,
  byte equality with `Money.format`, and parse round-trips for EUR/JPY/KWD;
  `adv money parse refuses digits beyond minor units and exponent forms stay exact`
  (WER-08) pins Inexact refusal, exact `1e3`, non-negative `-0.00`, and declared
  `std.Malformed` for `"12,34"` and `""`.
- **Write-path heap budget**: `budget money write is allocation free` (WER-20) — 1,000
  writes into a 64-byte reusable buffer perform exactly one allocation (the caller's
  buffer). Workspace `blood test` is now 682 tests, 0 failed.
- **Docs**: `docs/LIMITS.md` §16 records the two competitor gaps found in wave 22
  (allocation conservation proven only for n = 2..4, no locale-aware amount parsing, no
  ledger features); `docs/SECURITY.md` gains the Wave 23 review of the `Money.write` trust
  boundary; `proof/INV_MAP.md` regenerated (682 tests, 0 missing).

### Wave 24 (fuzz soak, budget ledger, arbitrary-n attempt)

- **Fuzz sanity soak (seed 20261230, 4,096 execs per target, 2 workers, 9 targets)**:
  36,864 execs, 0 failures, 0 rejected, 0 replays, 0 drifts, no witness token; wall 3m39s
  on the loaded shared Mac mini. Recorded in `docs/FUZZING.md` §6; the campaign of record
  stays `proof/coag_campaign.json`.
- **W22 budget ledger**: `slo.toml` gains `budget_ns_money_parse = 179`,
  `budget_ns_money_write = 470`, `budget_ns_money_chain_sum_1000 = 62600`
  (ceil 3 x the wave-22 baseline medians 59.51 / 156.52 / 20866.48 ns). Existing budgets
  unchanged.
- **Arbitrary-n allocation proof attempt**: an n = 8 largest-remainder SMT encoding was
  generated and z3 5.5.0 did not decide it within 240 s; the gap stays documented in
  `docs/LIMITS.md` §16 instead of being papered over.

### Wave 25 (wire-decode security pass + wider fuzz soak)

- **Security finding (fixed)**: `decode_book` accepted `"seq": 18446744073709551615` and the
  next `InvoiceBook.next_number` trapped with `integer_overflow` (`weregild/invoice.blood:427`)
  — a wire-to-trap denial-of-service path and a numbering reset. `InvoiceBook.from_parts`
  now refuses a counter at `u64::MAX` with `std.Malformed`; regression test `wire adversarial
  book seq at u64 max is refused as Malformed` (WER-22) also pins that `u64::MAX - 1` decodes
  and yields `INV-18446744073709551615`. `docs/SECURITY.md` gains the Wave 25 review.
- **Wider fuzz soak**: two fresh seeds (20261231, 20261232) x 16,384 execs per target x 9
  targets = 294,912 execs, 0 failures, 0 rejected, 0 replayed, 0 drifts, no witness token
  (`docs/FUZZING.md` §7).
- `proof/INV_MAP.md` regenerated (683 tests, 0 missing).

### Wave 26 (performance pass)

- **Invoice totals without a duplicated net**: `LineItem.tax` recomputed `LineItem.net`;
  `Invoice.totals` now calls the private `line_tax_from_net(item, net)` with the net it
  already has (2 multiplications per line instead of 3), and `LineItem.gross` does the same.
  `bench_invoice_totals_1000`: 545,009 -> 326,448 instructions/iter (-40%).
- **Billing run computes totals once**: `billing.invoice_doc` called `invoice.totals()` after
  `billing.run` had already computed them; a private `invoice_doc_with(invoice, seller,
  buyer, totals)` lets `run` pass its totals. `bench_billing_run_50`: 452,326 -> 368,674
  instructions/iter (-18%).
- **Audit chain walk reuses one sequence buffer**: `seq_digest_into(buf, seq)` with a single
  `Bytes` per `verify_chain` (link_hash_seq), halving the allocations of a 500-entry
  verify (1000 -> 501) and 935,835 -> 804,328 instructions/iter (-14%).
- **PDF content stream escapes in place**: `push_escaped_text(out, text)` writes the escaped
  bytes straight into the content-stream buffer instead of `escape_pdf_text` allocating a
  temporary `Bytes` + `str` per text operator. `bench_pdf_render_invoice_60`: 173,045 ->
  114,958 instructions/iter (-34%), allocations 179 -> 39.

### Wave 27 (perf pass, continued)

- **Billing PDF rows built in one buffer**: `billing.invoice_doc_with` composed each row text
  with `Money.write` into one `Bytes` instead of a four-part string template.
  `bench_billing_run_50`: 368,674 -> 349,807 instructions/iter (-5%), allocations 392 -> 321
  (-18%); `bench_billing_run`: 51,299 -> 49,998 insts, 75 -> 58 allocations.

### Wave 28 (Blood 0.0.26 upgrade)

- **Toolchain bumped to Blood 0.0.26** (`workspace.blood`, `slo.toml`, `inv.toml`,
  `.github/workflows/ci.yml`, `tools/ci.sh`, README badge/prerequisite/status; `blood pkg
  update` refreshed the six std deps).
- **Declared the deps 0.0.26 now enforces**: `weregild` test_deps `weregild.pdf` + `pdf`;
  `weregild.billing` test_dep `pdf`; `weregild.store` dep `merkle`; `weregild.fuzz` deps
  `coag.corpus` (caps .Fs) + `verify`.
- **Dependency bumps**: coag `v0.1.0` -> `v0.1.1` (fixes the missing `verify` dep in
  `coag.cov`), glotte `v0.4.0` -> `v0.5.0`; dropped the now-invalid
  `Grant { via: ["coag.campaign", "coag.corpus"] }` from `workspace.blood`.
- **ci.yml fix**: the coag campaign step asserted 8 targets, weregild.fuzz has 9.
- Gate after upgrade: check ok, lint 0, 683/683 tests, G0 OK (54 files), INV-id 683/0,
  API 163/163, trap 54/54, SMT 25 files / 188 checks unsat; CLI and quickstart example
  produce the same output as on 0.0.25.

### Wave 29 (store security pass + quiet-host benchmark blocked)

- **Store loader audit** (`docs/SECURITY.md` Wave 29): declared counts are range-checked
  before allocation; new adversarial test `store book adversarial seq at u64 max fails
  Malformed` (WER-22, WER-26) pins the store-level refusal and the `u64::MAX - 1` load.
- **Quiet-host benchmark rerun is blocked**: at 21:55 the 1-minute load average was 28.8
  (10 cores), above the crew's `load < 8` rule, so no wall-clock claim was published.
  Rerun when quiet: `uptime && blood bench weregild.bench --samples 8 --warmup-ms 50
  --min-ms 50 --compare bench/baseline.json` and `bash bench/competitor/compare.sh 3`.
  Instruction-count deltas (load-independent) stay the working perf numbers.

### Wave 30 (perf: audit payload digest without a heap copy)

- `payload_digest(payload)` hashes payloads of up to 127 bytes (an audit line) from a stack
  buffer instead of `std.bytes.of_str`; the index sites are allowlisted in
  `proof/trap_allowlist.txt` with the guard recorded in `docs/TRAP_AUDIT.md`.
  `bench_audit_verify_100`: 159,088 -> 138,274 insts/iter (-13%), allocations 101 -> 1;
  `bench_audit_append`: 7,954 -> 6,619 insts (-17%), allocations 10 -> 6.
- Docs: `docs/SECURITY.md` Wave 29 store loader audit; quiet-host benchmark rerun recorded
  as blocked (load 41 at 22:59, rule load < 8).

### Wave 31 (perf: billing draft builds its line list once)

- `billing.draft_invoice` collected lines through `Invoice.add_line`, which copies the whole
  `lines` vector per call (O(n^2) for an n-line request). It now fills one `Vec` and builds
  the Draft `Invoice` directly (`move request`), which removes the quadratic copy.
  `bench_billing_run_50`: 349,807 -> 282,750 insts/iter (-19%), allocations 321 -> 264,
  heap bytes 179,040 -> 82,600 (-54%); `bench_billing_run`: 49,998 -> 48,277 insts.
  `docs/API.md` signature row updated for `move request`.

### Wave 32 (perf: Money.add signed-magnitude fast path)

- `Money.add` now adds two 64-bit mantissas that already sit at the currency scale as a
  signed-magnitude integer add (`std.u64.carrying_add`, zero normalised to +0) and falls back
  to `Decimal.checked_add` + `wrap` for anything wider or with a differing scale.
  `bench_money_add`: 139.0 -> 50.2 instructions/iter (-64%), 0 allocations;
  `bench_money_chain_sum_1000`: 96,177 -> 92,365 insts (-4%).
  Tests: money suite 37/37; trap audit 56/56 unchanged.

### Wave 33 (post-0.0.26 fuzz soak + Money.add fast-path edge test)

- **Fuzz soak on the 0.0.26 tree**: seeds 20261233 and 20261234, 16,384 execs per target x 9
  targets x 2 seeds = 294,912 execs, 0 failures, 0 rejected, 0 replayed, 0 drifts, no witness
  token (`docs/FUZZING.md` §8).
- **Regression test for the Wave 32 `Money.add` fast path**:
  `money add fast path edges match decimal reference` (WER-18, WER-27) pins cancellation to
  +0, `i64::MAX + 1` at scale 2, carry into the high mantissa limb (`u64::MAX + 1`), and the
  JPY (0) / KWD (3) scale paths. 685 tests.

### Wave 34 (wire encode/decode cost review)

- Profiled `bench_wire_encode_invoice_1000` and `bench_wire_decode_invoice_1000` with throwaway
  probes (`bash bench/wire_profile.sh` reproduces them): the std JSON codec over the 4-field line
  record is ~71% of the encode path and ~91% of the decode path; `Decimal.to_str` is 28% of
  encode (~215 insts/call); `Money.parse` is 9% of decode. A hand-written line encoder measured
  1,898,733 insts and 3,000 allocations against 1,626,063 / 1,000 for the std encoder, so the std
  path stays. Numbers and conclusion in `docs/PERF.md` ("Wave 34"). No source change.

### Wave 35 (store escaping fast paths)

- `weregild.store`: `esc` now clones a field that contains no character needing an escape instead
  of running four whole-string `replace` passes, and `unesc` clones a field with no backslash
  instead of walking it scalar by scalar. `bench_store_load_events_200` 833,403 -> 506,058 insts
  (-39%), `bench_store_load_invoice` 102,528 -> 54,270 (-47%), `bench_store_save_invoice`
  125,165 -> 97,807 (-22%), `bench_store_save_events_200` 571,327 -> 506,169 (-11%).
- New test `store plain fields and single-char escapes round trip exactly` (WER-15) pins the plain
  and unicode fast paths and each single escape character. 686 tests.

### Wave 36 (store row parsing without split)

- `weregild.store`: `parse_events_section` and `parse_invoice_section` now locate their tab
  separators with a `field_end` byte scan and slice the row, instead of `split("\t")` plus a
  second clone per field. ABBA (2 arms each, 3 samples): `bench_store_load_events_200`
  496,305 -> 438,156 insts (-11.8%), 915 -> 615 allocs; `bench_store_load_invoice` 52,273 ->
  47,912 insts (-8.6%), 95 -> 75 allocs; book and anchor loaders unchanged.
- New adversarial test `store adversarial event and line rows with a wrong tab count fail
  Malformed` (WER-26, WER-17) covers short rows, extra fields and a non-numeric `at`. 687 tests.

### Wave 37 (benchmark baseline refresh)

- `bench/baseline.json` re-saved on the wave-36 tree: **48 rows** (the previous file had 47 and
  lacked `bench_money_sum_1000`), carrying the wave-30/31/32/35/36 instruction counts —
  `bench_store_load_events_200` 822,118 -> 441,412, `bench_store_load_invoice` 101,959 -> 48,660,
  `bench_billing_run_50` 388,189 -> 309,665, `bench_audit_verify_100` 159,088 -> 138,205.
  Three full-suite runs were merged by lowest `insts` per row and agreed within ~1% on 47 of 48
  rows. Captured at 1-minute load 44-53, so its `median_ns` columns are loaded wall-clock values
  and are not publishable; instruction and allocation columns are load-independent
  (`docs/PERF.md`, "Wave 37").

### Wave 38 (store load path without per-row clones)

- `weregild.store`: `unesc` now takes its field by `move` and hands the owned string straight back
  when nothing needs unescaping, and `parse_events_section` / `parse_invoice_section` take
  `move rows` and consume them with `for row in move rows`, skipping the four header rows by index
  instead of cloning each row out of the vector. ABBA (3 samples, two arms each):
  `bench_store_load_events_200` 437,077 -> 394,427 insts (-9.7%), allocs 615 -> 415;
  `bench_store_load_invoice` 48,520 -> 44,492 insts (-8.3%), allocs 75 -> 55. 687 tests.

### Wave 39 (store save path without temp row strings)

- `weregild.store`: `validate_doc` bounds line lengths with a single byte scan instead of
  `split("\n")`, and `build_events_section` / `build_invoice_body` push each column directly into
  the document buffer instead of formatting a temporary row string. ABBA (3 samples, two arms):
  `bench_store_save_events_200` 497,323 -> 341,880 insts (-31%), allocs 572 -> 73;
  `bench_store_save_invoice` allocs 107 -> 67; `bench_store_save_book` allocs 91 -> 86. 687 tests.

### Wave 40 (PDF writer fast paths)

- `weregild.pdf`: `clip_text` returns before the code-point walk when the byte length already fits
  the character budget, and `push_escaped_text` appends an escapable-free string in one
  `push_str` instead of a byte loop. ABBA (3 samples, two arms): `bench_pdf_render_invoice_128`
  224,052 -> 154,892 insts (-31%), `bench_pdf_render_invoice_60` 114,768 -> 81,993 (-28%),
  `bench_pdf_render_invoice_32` 61,928 -> 43,688 (-29%), `bench_pdf_render_invoice_1`
  23,866 -> 21,711 (-9%). Allocations unchanged. 687 tests.

### Wave 42 (documentation drift sweep)

- Brought the stated counts back in line with the live gates and the current tree across
  `docs/API.md`, `docs/RELEASE.md`, `docs/RELEASE_CHECKLIST.md`, `docs/SECURITY.md`,
  `docs/GOLDENS.md`, `docs/STATUS.md`, `docs/TRAP_AUDIT.md`, `docs/PERF.md`, `README.md`,
  `CLAIMS.md` and `RESUME.md`: 163 public functions (was 162 in several places), 56 trap
  sites (was 54), 687 tests (was 683), 54 G0 files (was 45), 48 benchmark rows (was 47),
  28 invariants (T3 20, was 27 / T3 19), 25 SMT files / 188 checks (was 24 / 178).
  Only current-state claims were changed: historical quotes stay untouched
  (`docs/RELEASE_EVIDENCE.md`, the dated WAVE 13/14/21 snapshots in `docs/SECURITY.md` and the
  WAVE 14 paragraph in `docs/RELEASE.md`). No source change.

### Wave 43 (one line-item row reader for book and invoice loads)

- `weregild.store`: extracted the private `line_item_row(row, move cur)` (the wave-36
  `field_end` scan plus its validation order) and made both `parse_invoice_section` and the book's
  `parse_invoice_body_at` call it, removing the duplicated `split("\t")` decoder. ABBA:
  `bench_store_load_book` 59,073 -> 57,705 insts (-2.3%), allocs 97 -> 93;
  `bench_store_load_invoice` 43,887 -> 42,820 insts (-2.4%). 687 tests.

### Wave 44 (journal and audit rows on the tab scan)

- `weregild.store`: the book's journal `ENTRY` row and the audit section's `ENTRY` / `PAYLOAD`
  rows now use the `field_end` tab scan instead of `split("\t")`; the audit change has no
  benchmark row of its own and is covered by the store suites. ABBA on
  `bench_store_load_book`: 57,912 -> 57,335 insts (-1.0%), allocs 93 -> 90. 687 tests.

### Wave 45 (fuzz soak on the wave-44 tree)

- Two fresh seeds (20261235, 20261236) x 16,384 execs per target x 9 targets = 294,912 execs:
  0 failures, 0 rejected, 0 replayed, 0 drifts, no witness token (`docs/FUZZING.md` §9). No
  source change.

### Wave 46 (baseline refresh on the wave-44 tree)

- `bench/baseline.json` re-saved from two full-suite passes merged by lowest `insts` per row
  (48 rows): `bench_pdf_render_invoice_128` 258,003 -> 160,311, `bench_store_save_events_200`
  504,942 -> 355,529, `bench_store_load_events_200` 441,412 -> 397,051,
  `bench_store_load_invoice` 48,660 -> 43,138. Loaded `median_ns` columns are not publishable
  (`docs/PERF.md`, "Wave 46").

### Wave 47 (invoice-book counter ceiling: published defect, fixed)

- **Defect (found by a red-team audit)**: `InvoiceBook.from_parts` accepted a counter of
  `u64::MAX - 1` (only `u64::MAX` was refused), so `InvoiceBook.next_number` reached
  `u64::MAX` after one call and the next call trapped with `integer_overflow` — a public trap
  against WER-17 — and `weregild.store.save_book` could write a `SEQ\t18446744073709551615`
  document that its own `load_book` refused (WER-26).
- **Fix**: `InvoiceBook.next_number` now fails `std.Overflow` when the counter is already
  `u64::MAX` (signature change, declared failure, book unchanged); `build_book_section` refuses
  to save a book at `u64::MAX` with `std.Malformed`. Call sites updated (`docs/ERRORS.md`,
  `docs/API.md`, `docs/TRAP_AUDIT.md` row 4). New tests `book next_number at the u64 counter
  ceiling fails Overflow instead of trapping` (WER-22, WER-17) and
  `store save_book refuses a book whose counter reached u64 max` (WER-26, WER-22). 689 tests.

### Wave 48 (six published defects from a second red-team audit: fixed)

- **`billing.run` recorded state on a failed run**: the book was rebound and the key journaled
  before the fallible totals/PDF stages, so a request that failed `EmptyInvoice` or `std.Overflow`
  left the caller's book mutated. The run now works on a clone and only assigns the caller's book
  after every fallible stage succeeds (`docs/ERRORS.md`).
- **CLI FX double rounding**: `weregild fx 0.03 USD GBP` returned `0.03` because the CLI converted
  through EUR twice. A generated `fx_convert` dispatches straight to `weregild.fx.to_target`
  (single rounding, WER-14); `0.03 USD -> GBP 0.02`.
- **CLI accepted tiny negative FX amounts** (`-0.001 KWD EUR`) because the sign was checked on the
  already-rounded EUR amount; the sign is now checked on the source text.
- **`pdf.page_count_for_rows(u64::MAX)`** overflowed (`(n + 31) / 32`); now `(n - 1) / 32 + 1`.
- **`pdf.text_width("A", u64::MAX)`** overflowed (`len * size * 7`); the product is now split as
  `(area / 10) * 7 + (area % 10) * 7 / 10`, exact and saturation-safe.
- **FX ceiling** (documented, not changed): an amount near the decimal maximum converting into a
  stronger currency overflows the intermediate product (`docs/LIMITS.md`).
- New tests `pdf text width and page count stay total at the u64 ceiling` (WER-16, WER-17),
  `billing failed run leaves the caller book unchanged` (WER-19, WER-02); CLI adversarial table
  gains two cases (now 35). 691 tests.

### Wave 49 (third red-team audit: model and gate tokenizer made total)

- `weregild.model`: `parse_rate` refuses a mantissa that would overflow `u64` and a fraction longer
  than 255 digits with `std.Malformed`; `ref_fx_convert` computes the scale sums in `u64` and refuses a sum above 100 with
  `std.Overflow` before narrowing into a `u8`; `ref_cycle_days`, `ref_cycle_overlap`,
  `ref_sum_lines`, `ref_window_sum` use saturating `i64` arithmetic; `ref_rate_graduated` and
  `ref_rate_volume` use saturating multiplies and bound their loop by the shorter of
  `prices`/`caps`.
- `weregild.gates`: `tokenize` no longer indexes out of range when a double-quoted string ends in a
  backslash (the scan index is clamped to the source length).
- New tests `model reference functions stay total at integer extremes` (WER-17, WER-24) and
  `INV gate scanner survives a string literal ending in a backslash` (WER-25). 693 tests.

### Wave 50 (store loaders enforce the 64 KiB field bound)

- Fourth red-team audit found the store loaders accepted a text field up to the 128 KiB line cap
  (`NUMBER`, event id/metric, keys, audit payloads), while the saver refuses anything whose escaped
  form exceeds 64 KiB — so a hostile file loaded into a value the writer then rejects.
  `unesc` now returns `None` (→ `std.Malformed`) when the escaped field exceeds `MAX_FIELD_BYTES`,
  matching the documented resource bound. New test `store adversarial a text field over 64 KiB is
  refused on load` (WER-26, WER-17). 694 tests.

### Wave 51 (baseline re-check on the wave-50 tree)

- `bench/baseline.json` merged with two full-suite passes (`--samples 5`, load 31-36); no row moved
  more than 4% against the wave-46 file, confirming the wave-47 to wave-50 correctness fixes did
  not disturb the hot paths. 48 rows.

### Wave 52 (README/doc refresh + doc-counts gate)

- Refreshed top-level docs after the overnight waves: `README.md` (nine → 9 coag fuzz targets,
  counts 695), `RESUME.md` rewritten to the wave-52 state, `ARCHITECTURE.md` toolchain pin
  0.0.26, `CLAIMS.md` snapshot header (wave-51 tree, Blood 0.0.26), `docs/STATUS.md` gate row.
  Quickstart commands re-run and byte-compared against the README output blocks.
- New gate `blood run weregild.gates.main -- --doc-counts`: recomputes the live counts (tests
  mapped to an INV-id, registry invariants with T3/T2/T4 split, proven status, hashed artifacts,
  mapped public functions, allowlisted trap sites, SMT files/checks, benchmark rows, coag fuzz
  targets, toolchain pin) and fails when a phrase quoted in `README.md` or `CLAIMS.md` no longer
  matches, or has been dropped. Wired into `tools/ci.sh`, the README command block and
  `docs/RELEASE.md`. Self-test `doc counts gate flags a drifted or missing quoted count`
  (WER-25). 695 tests.
- Stale registry claims fixed in `CLAIMS.md` (WER-28 is T3/proven with its artifact; totals now
  T2 1, T3 20, proven 20, stated 1 (WER-21), 20 hashed artifacts), `docs/RELEASE.md` (toolchain
  0.0.26, 20/20 hashed artifacts, WAVE 14 paragraph relabelled historical) and
  `docs/RELEASE_CHECKLIST.md` (toolchain and 695-test snapshot).

### Wave 53 (doc-counts gate covers STATUS, RELEASE and RELEASE_CHECKLIST)

- `--doc-counts` now also checks the counts quoted in `docs/STATUS.md`,
  `docs/RELEASE_CHECKLIST.md` and `docs/RELEASE.md` (gate table rows, tier/status split,
  artifact-hash total, SMT files/checks, "expect:" lines in the release command list, the
  toolchain pin), in addition to `README.md` and `CLAIMS.md`. Missing or drifted phrases fail
  the gate. No quoted number changed except the toolchain bump below. 695 tests.

### Wave 54 (Blood 0.0.28 toolchain migration)

- Workspace pin moved to `toolchain: "0.0.28"` with an explicit `source` on every root Grant
  (`aorte` → `https://github.com/anomalyco/blood.git` path `pkg/config`, `coag.fit` path `fit`,
  `coag.report` path `report`, and a new `coag.cov` path `cov` grant), `package.lock` refreshed
  (`blood pkg update`: decimal/merkle/pdf/toml/verify/config to the 0.0.28 tag, `glotte` v0.8.0,
  `aorte` v0.1.2, `coag` v0.2.5).
- Dependency table in `docs/RELEASE.md`, the proof-hole ledger dependences
  (`PROOF_HOLES.md` glotte v0.8.0, aorte v0.1.2, H-10 toolchain 0.0.28), `AGENTS.md`,
  `ARCHITECTURE.md`, `inv.toml`, `slo.toml` and `tools/ci.sh` follow the pin.
- Blind review caught the CI workflow still installing Blood 0.0.26: both
  `.github/workflows/ci.yml` install steps now request 0.0.28, and `--doc-counts` reads that
  file too, failing when `Install Blood <pin>` or `--version <pin>` drifts from
  `workspace.blood`. Live docs still quoting 0.0.25 (`AGENTS.md`, `docs/CONTRACTS.md`,
  `docs/EXAMPLES.md`, `docs/LIMITS.md`) bumped.
- Gate run on the migrated tree: `blood check` ok, `blood lint` 0 findings, `blood test`
  695/695, G0 no-float 54 files, INV-id 695/0, API coverage 163/163, trap audit 56/56,
  doc-counts OK (toolchain 0.0.28), SMT 25 files / 188 checks, failed 0.

### Wave 55 (credit notes and the credit ledger)

- New library module `weregild.credit`: `CreditNote<C>` reverses all or part of an issued
  invoice with ordinary invoice `LineItem`s and `CreditNote.totals` delegating to
  `Invoice.totals` (same single-rounding arithmetic, WER-01); lifecycle
  `Draft -> Issued -> Void` with `add_line` only on Draft and `issue` requiring a line, a
  number and an invoice reference.
- `CreditLedger<C>` tracks the cumulative gross credited per invoice number, a journal of
  applied idempotency keys and the credit-note number counter: `next_number` issues
  `PREFIX-000001`, ... gap-free; `apply` accepts an Issued note with a positive total only
  while the cumulative credit stays at or below the invoice gross (else `OverCredit`),
  replays a recorded key without mutating anything and records nothing on refusal.
- Two new invariants, both proven: **WER-29** (credit conservation + over-credit bound)
  and **WER-30** (credit numbering + idempotency), with z3 SMT proofs
  `proof/smt/wer29_credit_bound.smt2` (7 checks) and
  `proof/smt/wer30_credit_numbering.smt2` (9 checks). 10 new tests (705 total, all
  `WER-29`/`WER-30`-tagged), 16 new public functions mapped (179/179), 7 new guarded
  index sites allowlisted (63/63), `docs/API.md`, `docs/ERRORS.md`, `SPEC.md` §3b and
  `docs/LEMMAS.md` L6 updated.
- Blind review caught two real holes, both closed with regression tests: (1) the over-credit
  cap was trusted from the caller's `invoice_gross` on every call, so a later credit could
  name a bigger gross and pass the bound; the ledger now stores the cap fixed by the first
  credit and fails `GrossMismatch` on a different later value. (2) `CreditNote` fields are
  `pub`, so a forged `Issued` note bypassed `issue` validation; `apply` now rejects a note
  with no line, no number or no invoice reference before any mutation. Doc counts the gate
  did not read (`28 invariants`, `163 entries`, `25 files / 188 checks`, `63 sites`) were
  found stale and fixed, and `--doc-counts` now checks those phrases too. 707 tests, 66
  allowlisted trap sites.

### Wave 56 (credit notes over the wire, TLA+ idempotency model merged)

- Merged the TLA+ branch: `specs/weregild_invoice_idempotency.tla` with four TLC configs
  (main + replay/failed/rebind mutants), gate `tools/tla_idempotency.sh` (now wired into
  `tools/ci.sh`, `docs/RELEASE.md` and the checklist; `proof/tla_invoice_idempotency.json`
  records toolchain 0.0.28). WER-02's mechanism names the model; `docs/STATUS.md` gains a
  G-TLA gate row.
- Credit ledger plumbing: `CreditLine` / `CreditJournalRecord` views, `CreditLedger.credited_lines`,
  `.journal` and `.from_parts` (distinct keys and invoice numbers, credited <= gross,
  counter below `u64::MAX`).
- Wire codecs for credit notes and credit ledgers: `encode_credit_note`,
  `decode_credit_note`, `encode_credit_ledger`, `decode_credit_ledger` (WER-15 statement
  extended to both).
- Blind review blocked on two gaps, both closed: `CreditLedger.from_parts` accepted
  ledgers the in-memory API could never produce (a view disagreeing with its journal
  notes, a Draft or empty note in the journal, a negative credited total) — it now
  re-validates every note (well formed, Issued, positive total) and requires each view's
  credited total to equal the sum of its notes' totals; and several doc counts the wave
  touched were stale (54 files, T3 20, 56 sites, 66/72 traps). 5 new tests (712 total),
  79 allowlisted trap sites.

### Wave 57 (EN 16931 / UBL 2.1 invoice XML export)

- New library module `weregild.einvoice`: `Party` (name, VAT id, ISO alpha-2 country),
  `escape_xml`, `valid_issue_date` and `to_ubl`, which renders a deterministic UBL 2.1
  invoice XML (document id, issue date, currency, supplier/customer parties with VAT
  scheme, `TaxTotal`, `LegalMonetaryTotal` and one `cac:InvoiceLine` per line with net,
  unit price and VAT percent) straight from `Invoice.totals()` and `LineItem.net`.
- Invariant **WER-31** (T3/proven): golden and injection tests in
  `weregild/einvoice_tests.blood` (exact amount strings, line counts, byte determinism,
  5-character escape probe, 6 typed refusals, 11 date probes) plus z3 string proof
  `proof/smt/wer31_einvoice_escape.smt2` (7 checks) that escaped text never carries a raw
  `<` or `>` and that entities are well formed. Artifact `proof/wer31_einvoice.json`
  (67 checks, hashed).
- Blind review blocked on two live defects, both fixed with regression tests:
  `valid_issue_date` accepted impossible dates (`2026-02-31`, non-leap `2023-02-29`,
  `0000-01-01`) — it now uses month lengths and the leap-year rule with year 0001..9999;
  and `escape_xml` passed C0 control bytes through, so a U+0001 in any text field made the
  document not well-formed XML — `to_ubl` now refuses a field with a character XML 1.0
  forbids (`EinvoiceError.InvalidCharacter`, predicate `xml_text_ok`), and blank number or
  party fields count as missing. Stale doc numbers (badge alt, CLAIMS total, trap count,
  hashed artifact count, invariant rows for WER-29/30/31, API_COVERAGE snapshot) were
  refreshed.
- 7 new tests (719 total), 5 new public functions mapped (195/195), 24 new guarded trap
  sites allowlisted (103/103), docs (`API.md` section, `ERRORS.md`, `SPEC.md` §3c, README).

### TLA+ models merged (credit ledger + vendored tlc.sh)

- Merged `tla/weregild-credit-ledger`: `specs/weregild_credit_ledger.tla` with four TLC
  configs (main + over-credit, duplicate-key and wrong-sum mutants), gate
  `tools/tla_credit_ledger.sh`, `docs/TLA_CREDIT_LEDGER.md` and `proof/tla_credit_ledger.json`.
  WER-29 and WER-30 mechanisms name the model; `docs/STATUS.md` gains a G-TLA-CREDIT row.
- Merged `tla/t2-and-runner`: vendored multi-platform pinned `tools/tla/tlc.sh` (macOS
  arm64, Linux x86_64, Linux arm64), preferred by `tools/tla_idempotency.sh`; WER-02 stays T3.
- Both TLA gates are wired into `tools/ci.sh`, `docs/RELEASE.md` and the release checklist.

### Wave 58 (credit ledger persistence in the store)

- New store adapters: `save_credit_ledger` / `load_credit_ledger` write and read a
  `@credit` section (currency code, number counter, credited-invoice views with their
  fixed gross cap, and journal entries with the recorded notes and their lines), through
  the same atomic write, size caps and re-validation as every other section. Loading
  rebuilds through `CreditLedger.from_parts`, so a tampered view, a note the ledger API
  could not have recorded, a duplicate key or a `u64::MAX` counter all fail `std.Malformed`.
- Blind review caught a trap on a hostile document: `parse_credit_section` passed the
  `JOURNAL` row count straight to `Vec.with_capacity`, so a tampered count of
  `18446744073709551615` aborted with an arena OOM instead of failing `std.Malformed`.
  The count is now bounded by the section's row count (as the book parser does), with a
  regression test for the oversized count.
- 5 new tests in `weregild.store/store_credit_tests.blood` (724 total): round trip of a
  three-credit ledger across two invoices with replay and numbering after load, empty
  ledger round trip, wrong currency and tampered credited amount rejection, unicode
  keys/descriptions with tabs and newlines, and the oversized-count refusal.

### Wave 59 (CLI surface for e-invoice export and credit notes)

- `weregild einvoice`: builds a one-line issued EUR invoice (VAT 20%) and renders it as
  UBL 2.1 XML with `weregild.einvoice.to_ubl` — `--out`, `--number`, `--net`, `--seller`,
  `--seller-vat`, `--seller-country`, `--buyer`, `--buyer-vat`, `--buyer-country`,
  `--date`. Refusals print a `einvoice error:` line and exit 1.
- `weregild credit`: issues a zero-VAT credit note, applies it to a fresh `CreditLedger`
  against `--gross`, prints `credit: invoice=… credited=… outstanding=…`, and with `--out`
  writes the ledger JSON (`encode_credit_ledger`). Over-credit, non-positive amount and
  bad decimals fail with `credit error:` and exit 1.
- 2 new CLI tests (`weregild.cli/cli_credit_tests.blood`, 726 total) and 14 new cases in
  `tools/cli_adversarial.sh` (49 passed, 0 failed).

### Wave 60 (credit note PDFs)

- `weregild.pdf` gains `CreditNoteDoc` and `render_credit_note`: a credit note prints
  through the invoice layout under a `CREDIT NOTE` banner, with `CREDIT NOTE: <number>`
  in the header and `Credits invoice: <invoice_number>` on the date line. `InvoiceDoc`
  gains optional `title` and `reference` fields (defaults keep every existing constructor
  valid).
- Blind review blocked on two live defects, both fixed: a credit note longer than one
  page printed `Invoice <number> (continued)` on page 2+ instead of the credit-note label,
  and the date and `Credits invoice:` reference shared one line that overflowed the page
  when either was long (the reference could fall off-page entirely). The continued header
  now uses the document title, the reference has its own line in a compact header block,
  and the header number/reference budgets are clipped for credit notes; invoice bytes are
  unchanged.
- WER-16 statement extended to credit notes; 4 new tests in
  `weregild.pdf/credit_pdf_tests.blood` (730 total) validate the output through `pkg/pdf`
  (version 1.7, page count, extracted text) and cover the multi-page boundary, the
  continued-page label, the reference clipping and byte determinism.

### Wave 61 (credit note document mapping and CLI PDF)

- `weregild.billing.credit_note_doc` mirrors `invoice_doc`: one text line per credited line
  (`description qty x unit = net`) plus the exact formatted note totals and the credited
  invoice number, ready for `weregild.pdf.render_credit_note`.
- `weregild credit --pdf <path>` now also writes the credit note PDF from the applied note;
  two new adversarial CLI cases (51 passed, 0 failed).
- 1 new test (`weregild.billing/credit_note_doc_tests.blood`, 731 total) checks the mapped
  lines, totals and the rendered PDF text through `pkg/pdf`.

### Wave 62 (locale-aware amount parsing)

- `weregild.format.parse_money(text, locale_tag, cur)` inverts the numeric form a locale
  writes: the decimal separator is probed from glotte (format `1.5` with one fraction
  digit), grouping separators (space, no-break space, narrow no-break space, apostrophe,
  right single quote, or the non-decimal of `.`/`,`) are accepted only in well-formed groups
  — a first group of one to three digits and every later group of exactly three — and the
  normalised decimal is handed to the exact `Money.parse`. An empty, sign-only or
  non-numeric amount, a repeated decimal separator, a trailing separator, a malformed group,
  a currency code or symbol, and an unparseable locale tag all fail `std.Malformed`; digits
  beyond the currency's minor unit fail `decimal.Inexact` rather than rounding; trailing zeros
  rescale exactly. Grouping separators must be a single kind per amount. ASCII digits
  only: a locale that formats non-Latin digits falls back to the `.` decimal separator.
- Closes the documented `docs/LIMITS.md` gap "no locale-aware amount parsing"; the remaining
  limits (ASCII digits, no currency symbol, glotte formats `de-CH` with `de-DE` separators)
  are recorded there.
- WER-32 registered (T3, target T2, proven, `proof/wer32_locale_parse.json`); 7 new tests in
  `weregild/format_parse_tests.blood` (738 total, 65 assertions) over 8 locales, EUR and KWD
  minor units, 19 malformed inputs and the inexact/overflow probes; API coverage 196/196,
  trap audit 105/105 (two new sites allowlisted).

### Wave 63 (bank-statement ingest and reconciliation)

- `weregild.reconcile` (new module `weregild/reconcile.blood`) adds `Payment`, `ReconLine`,
  `Payment.new`, `parse_payments` and `reconcile`. `parse_payments(text, locale_tag, cur)`
  reads comma-separated `date,amount,reference` rows — LF or CRLF, an optional
  `date,amount,reference` header, blank rows skipped, fields trimmed and never quoted — with
  the amount parsed through `format.parse_money` (WER-32) and a Gregorian calendar date
  check (year 1..9999, 29 February only in a leap year); a wrong field count, a field
  containing a double quote, a bad date, an unparseable
  locale tag, a zero or negative amount and sub-minor digits all fail a declared error.
  `reconcile(payments, invoices)` settles each payment against `Issued` invoices only:
  exact reference-and-gross first, then a unique matching gross; ambiguous or unknown
  payments stay unmatched, each invoice settles at most once and the result is one line per
  payment in input order.
- WER-33 registered (T3, target T2, proven, `proof/wer33_reconcile.json`); 6 new tests
  (744 total, 56 assertions) in `weregild/reconcile_tests.blood`; API coverage 199/199; trap
  audit 121/121 (16 new sites allowlisted); doc counts synced; `docs/LIMITS.md` narrowed to
  the remaining ledger gaps (partial payments, persisted reconciliation journal).

### Wave 64 (partial payments and cascade settlement)

- `weregild.reconcile` gains `Settlement`, `Reconciliation` and `settle(payments, invoices)`:
  each payment is applied first to the first `Issued` invoice its reference names, up to
  that invoice's outstanding balance, then any remainder cascades across the remaining
  `Issued` invoices in input order. Balances never go negative, `Draft`/`Paid`/`Void`
  invoices and `Issued` invoices with a non-positive gross are never settled (their totals
  are never read, so a broken draft cannot block a real invoice), a non-positive payment
  fails `std.Malformed`, leftover money is reported as `unapplied_minor`, and the outcome
  depends only on the inputs. All arithmetic stays in exact minor units; the unapplied
  accumulator is overflow-guarded (`std.Overflow`).
- WER-34 registered (T3, target T2, proven, `proof/wer34_settlement.json`); 7 new tests
  (751 total, 58 assertions) in `weregild/settle_tests.blood`; API coverage 200/200; trap
  audit 138/138 (17 new sites allowlisted); doc counts synced; `docs/LIMITS.md` narrowed to
  the remaining ledger gaps (persisted reconciliation journal, multi-currency conversion,
  payment fees and refunds).

### Wave 65 (reconciliation journal persistence and resume)

- `weregild.store` gains an atomic `@recon` section: `save_reconciliation` writes the
  currency, the unapplied total and one `SETTLE` row per settlement (invoice number, gross,
  paid, outstanding) and `load_reconciliation` reads it back, refusing a foreign currency, a
  count that disagrees with the rows, a negative or above-gross paid amount, an outstanding
  amount that is not `gross - paid`, an empty invoice number, two rows for the same invoice
  and a document without `@recon`; the save path runs the same document validation as every
  other store writer, so a file it writes always loads back.
- `weregild.reconcile.resume(prior, payments, invoices)` continues a loaded journal: each
  prior settlement seeds that invoice's already-paid amount and the new payments are applied
  with the `settle` rules; a prior naming an absent or non-`Issued` invoice, a gross that
  differs from the invoice gross, a paid amount outside `0..=gross` or the same invoice named
  twice fails `std.Malformed`; the unapplied total restarts at zero because the prior run's
  unapplied money was already reported.
- WER-35 registered (T3, target T2, proven, `proof/wer35_recon_journal.json`); 5 new tests
  (756 total, 41 assertions) in `weregild.store/store_recon_tests.blood`; API coverage
  201/201; trap audit 145/145; doc counts synced; `docs/LIMITS.md` narrowed (persisted
  journal closed, remaining gaps are multi-currency conversion, refunds and payment fees).

### Wave 66 (settlement refunds)

- `weregild.reconcile.refund(prior, invoice_number, amount)` lowers one settlement's paid
  amount and re-opens its outstanding balance by the same amount, carrying every other
  settlement and the unapplied total unchanged so a later `resume` continues from the
  refunded state. An unknown or empty invoice number, a zero or negative refund, a refund
  larger than what was paid and a prior naming the invoice twice fail `std.Malformed`.
- WER-36 registered (T3, target T2, proven, `proof/wer36_refund.json`); 6 new tests
  (762 total, 65 assertions) across `weregild/refund_tests.blood` and
  `weregild.store/store_recon_tests.blood`; API coverage 202/202; trap audit 147/147; doc
  counts synced; `docs/LIMITS.md` narrowed (a refund records no reason or date).

### Wave 67 (cross-currency settlement)

- `weregild.reconcile.settle_converted(payments, invoices, table, rounding, cur)` settles
  invoices from payments made in another currency: every payment is converted through the
  EUR cross of the FX table with one rounding into the invoice currency (`WER-14`
  `to_target`), then applied with the `settle` rules. Both currency codes must be
  carried by the FX table — for a table currency, paying in the invoice currency is the
  `WER-14` identity — and a payment that converts to zero or below, an unknown source or
  target currency code and a refused rounding fail their declared error; `108.23 USD`
  settles a `100.00 EUR` invoice exactly.
- WER-37 registered (T3, target T2, proven, `proof/wer37_fx_settle.json`); 4 new tests
  (766 total, 25 assertions) in `weregild/convert_tests.blood`; API coverage 203/203; doc
  counts synced; `docs/LIMITS.md` narrowed (payment fees and a per-payment rate date remain
  out of scope).

### Wave 68 (payment-processor fees at settlement)

- `weregild.reconcile.settle_with_fee(payments, invoices, fee_bps, rounding, cur)` deducts
  `fee_bps` basis points of each payment, computed in exact decimal arithmetic and rounded
  once into the currency's minor unit with the caller's rounding, and applies only the net
  with the `settle` rules. A rate above 10000 basis points and a payment whose net is zero or
  negative fail `std.Malformed`; `fee_bps == 0` settles exactly like `settle`.
- WER-38 registered (T3, target T2, proven, `proof/wer38_fees.json`); 5 new tests
  (771 total, 27 assertions) in `weregild/fee_tests.blood`, including a rounding-mode
  differential on a 2.5-cent tie (half-even 2, half-away-from-zero 3); API coverage 204/204; trap audit
  151/151; doc counts synced; `docs/LIMITS.md` narrowed (no per-payment fee record or bundled
  fee schedule).

### Wave 69 (CLI reconcile command)

- `weregild reconcile --csv PATH [--locale en-US] [--invoices NUMBER:GROSS,...] [--fee-bps N]`
  exposes the bank-statement ingest and settlement chain (WER-33, WER-34, WER-38) on the
  command line: it reads a `date,amount,reference` CSV, builds one zero-VAT `Issued` invoice
  per `NUMBER:GROSS` pair, settles the statement with `settle_with_fee` (HalfEven, 0 basis
  points for none) and prints one `reconcile: NUMBER gross=… paid=… outstanding=…` line per
  invoice plus `reconcile: unapplied=…`. A missing or unreadable CSV, a malformed invoice
  list, a non-numeric or above-10000 fee rate, a malformed or non-calendar statement row and
  a payment netting to zero fail with a `reconcile error:` line and exit 1.
- The statement reader also strips a leading UTF-8 byte-order mark, so a spreadsheet export
  saved with a BOM parses; a zero-gross invoice is refused by the command.
- 3 new CLI tests (`weregild.cli/cli_reconcile_tests.blood`, 774 total) and 9 new
  `tools/cli_adversarial.sh` cases (60 passed, 0 failed).

### Wave 70 (SMT proof of the fee settlement and refund bounds)

- New z3 SMT-LIB2 proof `proof/smt/wer38_settle_bound.smt2` (5 obligations, all `unsat`)
  for the WER-38 settlement core and the WER-36 refund: a settled balance stays inside
  `[0, gross]` with `paid + outstanding = gross`, the applied amount never exceeds the gross
  nor the net, a second payment on the same invoice keeps `paid` inside the gross (the cascade loop itself is covered by the WER-34 tests), a
  refund of at most the paid amount keeps `paid` non-negative and raises `outstanding` by
  exactly the refunded amount, and a refund above what was paid leaves the accepted domain.
- WER-38 `extra_artifacts` now names the SMT file; the SMT suite is 29 files / 216 checks,
  `docs/SMT_PROOFS.md` gains §10 and the quoted counts in README, CLAIMS, STATUS, RELEASE
  and RELEASE_CHECKLIST follow.

### Wave 71 (SMT proof of the three-invoice cascade bound)

- New z3 SMT-LIB2 proof `proof/smt/wer34_cascade_bound.smt2` (6 obligations, all `unsat`)
  for the WER-34 greedy cascade: every applied amount stays inside its own invoice's gross,
  applied plus unapplied equals the payment, the unapplied remainder is the payment above the
  total gross, each outstanding balance is gross minus paid and the outstanding total equals
  total gross minus total applied, and two successive payments on one invoice keep the
  settled amount inside the gross without losing the first payment.
- WER-34 `extra_artifacts` names the SMT file; the SMT suite is 30 files / 222 checks,
  `docs/SMT_PROOFS.md` gains §11 and the quoted counts follow.

### Wave 72 (TLA+ model of settlement, cascade and refunds)

- New TLA+ model `specs/weregild_settlement.tla` with configs
  `specs/weregild_settlement.cfg` and two mutants: `Pay(p, ref)` applies a payment to the
  invoice its reference names then cascades over the invoices in order (each step capped by
  the outstanding balance) and `Refund(i, r)` lowers a paid amount only when it covers the
  refund. It checks `Bound` (`0 <= paid[i] <= gross(i)`) and `TotalBound` over two invoices
  (gross 4 and 3 minor units), payments 1..4, refunds 1..3 and at most four operations.
- Gate `tools/tla_settlement.sh` runs the three configs: main is clean (740 states, 69
  distinct) and both mutants — over-settle and over-refund — violate `Inv` as expected.
  Wired into `tools/ci.sh`, documented in `docs/TLA_SETTLEMENT.md`, recorded in
  `proof/tla_settlement.json` and listed as a WER-34 extra artifact.

### Wave 73 (release gate verification run)

- Full release gate exercised end to end in one uninterrupted run:
  `bash tools/ci.sh --with-cli --db /tmp/wg-ci-73` -> `PASS: weregild release gate
  (15 steps)` (check, lint, 774 tests, G0 no-float 66 files, INV-id, API coverage 204/204,
  trap audit 152/152, doc counts, SMT 30/222, the three TLA+ gates, and 60 adversarial CLI
  cases). The bench comparison was skipped for this run because the shared host's load was
  above 8, so no timing claim is made. `docs/STATUS.md` records the run under its finish gate
  and `RESUME.md` points at it.
- The verification run caught a stale quoted count: STATUS, CLAIMS, RELEASE_CHECKLIST,
  RESUME and CHANGELOG said the G0 no-float scan covers 59 files while the gate scans 66.
  Every quote now says 66, and the doc-counts gate checks the G0 file count as a phrase so it
  cannot drift again.

### Wave 74 (store single-writer lock and locale parsing hardening)

Two parallel lanes, integrated:

- **Store lock** (`WER-39`): `weregild.store.acquire_lock(path)` creates `<path>.lock` with an
  exclusive create (`ReadWriteCreateNew`) and writes a holder token, so a second writer's
  acquire fails `std.Malformed`; `release_lock(path)` removes it idempotently and
  `lock_is_held(path)` reports it. The lock is advisory — no `save_*` call takes it — and a
  stale lock is the caller's to clear; `docs/LIMITS.md` §10 and `docs/STORE.md` now say
  exactly that. 3 new tests, 17 assertions (`weregild.store/store_lock_tests.blood`),
  artifact `proof/wer39_store_lock.json`.
- **Locale parsing hardening** (`WER-32` extension): `format.parse_money` now normalises the
  digits of the Arabic-Indic (U+0660..0669), Extended Arabic-Indic (U+06F0..06F9), Devanagari
  (U+0966..096F) and fullwidth (U+FF10..FF19) numbering systems, accepts the Arabic decimal
  separator (U+066B) and thousands separator (U+066C), probes Latin vs Indian grouping from
  glotte, and strips one leading or trailing ISO code or currency symbol with optional spaces,
  no-break spaces and bidi marks. Foreign, repeated or amount-less markers are refused.
  `weregild/format_parse_tests.blood` grows from 7 test groups / 70 assertions to 11 / 104,
  covering round trips for `en-US`, `fr-FR`, `ar-EG`, `ar`, `fa`, `fa-IR`, `hi`, `hi-IN` and
  `he-IL`; `proof/wer32_locale_parse.json` rehashed.
- Totals after the merge: 781 tests, 39 invariants (31 T3, 31 proven, 29 hashed artifacts),
  API coverage 204/204, trap audit 159/159.

## Wave 75 — the lock protects the writers

- **Locked writers** (`WER-39`): every public document writer in `weregild.store` now has a
  lock-holding twin — `save_invoice_locked`, `save_book_locked`, `save_credit_ledger_locked`,
  `save_events_locked`, `save_audit_locked`, `save_invoice_with_audit_locked`,
  `save_anchor_locked`, `save_reconciliation_locked`, `append_audit_locked`. Each acquires
  `<path>.lock` first, runs the unchanged plain writer, and releases the lock on success and
  on failure, so a held lock fails `std.Malformed` without touching the document and a failed
  save never leaves the lock behind. `needs { std.sys.Fs }` (plus `StoreError` on
  `append_audit_locked`); the plain writers are unchanged and remain advisory.
- **Stale-lock policy**: `acquire_lock_ttl(path, ttl_ms)` records `created_ns=<wall_ns>` in
  the lock file and steals a lock whose recorded age exceeds `ttl_ms` (one exclusive-create
  retry); a younger lock, or one written by plain `acquire_lock` with no timestamp, still
  fails `std.Malformed`. `weregild.store`, `weregild.bench` and `examples` gain the
  `std.sys.Clock` capability.
- 6 new lock tests (788 total); `docs/STORE.md`, `docs/LIMITS.md` §10 now describe writes as
  serialised under the lock; totals 39 invariants (31 T3, 31 proven, 29 hashed artifacts),
  API coverage 204/204, trap audit 159/159.

## Wave 76 — refund metadata, per-payment rate date, allocation proof to n=9

Two parallel lanes, integrated:

- **Refund metadata** (`WER-36`): `RefundRecord { invoice_number, amount_minor, reason, date }`
  and `RefundJournal { reconciliation, refunds }`, plus
  `reconcile.refund_recorded(prior, invoice_number, amount, reason, date)`. The reason is
  trimmed, non-empty, at most 200 bytes and free of C0/DEL control bytes; the date must be a
  real `YYYY-MM-DD` calendar date; every existing record is re-validated and the existing
  `refund` rules still apply. `refund` itself is unchanged. 3 new tests.
- **Per-payment FX rate date** (`WER-37`): `reconcile.settle_converted_dated(payments,
  invoices, tables, rounding, cur)` converts each payment through the table whose
  `FxTable.date` equals that payment's own date — duplicate table dates, an empty table list,
  a payment date with no table and a bad currency code all fail `std.Malformed`. The bundled
  `FxTable.from_date` row carries the same rates for every date, so the date selects the
  table but cannot yet change the rate (documented in `docs/LIMITS.md`). 3 new tests.
- **WER-07 allocation proof extended to n = 2..9** (`proof/smt/wer07_allocate_n5..n9.smt2`,
  32 new check-sat obligations): the n=4 encoding timed out at n=5, so the new files use a
  linear rank key `K_i = n·r_i + (n−1−i)` and assert `W·L = Σ r_i`, which the division
  constraints already entail. `sh proof/smt/run.sh` reports `files=35 checks=242 failed=0`;
  `docs/SMT_PROOFS.md`, `docs/LIMITS.md` §16, `inv.toml` WER-07 extra artifacts and
  `proof/wer07_allocate.json` updated. No arbitrary-n proof; n ≥ 10 is unencoded.
- Totals after the merge: 794 tests, 39 invariants (31 T3, 31 proven, 29 hashed artifacts),
  API coverage 206/206, trap audit 174/174, SMT 35 files / 242 checks.

## Wave 77 — TLA+ model of billing run conservation and replay

- New TLA+ model `specs/weregild_billing_run.tla` with configs
  `specs/weregild_billing_run.cfg` and five mutants: `run()` totals equal the sum of line
  nets/taxes, a replayed key returns the recorded invoice and totals without mutating the
  journal or number sequence, a failed empty request records nothing, a fresh key appends
  one journal entry and advances the sequence, and distinct keys map to distinct invoice
  numbers. It checks `Conservation`, `ReplayIdentical`, `ReplayNoMutation`,
  `FailedNoMutation`, `AppliedRecords`, `JournalUnique` and `DistinctResponses` over two
  keys, three non-empty requests, one empty request and a three-entry journal.
- Gate `tools/tla_billing_run.sh` runs the six configs: main is clean (601 states, 75
  distinct) and the replay, overwrite, totals, partial and nokey mutants all violate `Inv`
  as expected. Wired into `tools/ci.sh`, documented in `docs/TLA_BILLING_RUN.md`, recorded
  in `proof/tla_billing_run.json` and listed as a WER-19 extra artifact.

## Wave 77 — durable store writes, an OS lock, a CLI refund, and a Billing-run TLA model

- **Durable atomic writes** (`weregild.store`, LIMITS §4): every document writer now goes
  through one private `durable_write` — temp file (`O_EXCL`) → write → `std.sys.Fs.sync`
  (`SyncMode.Stable`, `fsync`/`F_FULLFSYNC`) → close → atomic rename → directory sync. A
  failed directory sync leaves the new file in place; failures stay `std.sys.IoError`.
- **OS advisory lock** (`WER-39`): `struct StoreGuard`, `lock_exclusive(path)` and
  `unlock_exclusive(move guard)` take an `FlockMode.ExclusiveNonBlocking` lock on a
  `<path>.oslock` sidecar — contention fails `std.Malformed`, and the kernel releases the
  lock on close or process death, so there is no stale lock and no TTL race. The existence
  lock (`acquire_lock` / `release_lock` / `acquire_lock_ttl`) is unchanged and still the
  portable path. 3 new tests (`store_durability_tests.blood`).
- **CLI refund**: `weregild refund --invoice INV-… --paid 100.00 --amount 25.00
  --reason "returned goods" --date 2026-12-31 [--gross …]` runs `refund_recorded`, prints the
  journal state and the record, and exits 1 with a `refund error:` line on stderr for an
  over-refund, a non-positive or unparseable amount, a blank or over-200-byte reason, an
  invalid date, a paid amount above gross or a blank invoice. 4 new tests
  (`cli_refund_tests.blood`).
- **TLA+ billing-run model** (`WER-19`, from the `tla/weregild-billing-run` lane):
  `specs/weregild_billing_run.tla` with 6 configs (main clean, five mutants violating `Inv`),
  `tools/tla_billing_run.sh`, `docs/TLA_BILLING_RUN.md`, `proof/tla_billing_run.json`; the
  release gate is now 16 steps.
- Totals after the merge: 801 tests, 39 invariants (31 T3, 31 proven, 29 hashed artifacts),
  API coverage 206/206, trap audit 174/174, SMT 35 files / 242 checks.

## Wave 78 — the refund journal persists, and two more TLA+ models

- **Refund journal in the store** (`WER-36`, `WER-35`, `WER-39`, `WER-26`):
  `store.save_refund_journal(path, journal, cur)`, `store.load_refund_journal(path, cur)` and
  `store.save_refund_journal_locked` write and read a `@refunds` section —
  `WEREGILD-STORE\t1`, `@refunds`, `CUR`/`UNAPPLIED`, `SETTLE` rows and `REFUND` rows
  (invoice, amount, reason, date, escaped like every other field). Save and load both
  enforce the same rules: currency match, `unapplied >= 0`, matching counts, unique
  non-empty invoice numbers, `0 <= paid <= gross`, `outstanding == gross - paid`, positive
  refund amounts, a valid reason (trimmed, non-empty, ≤200 bytes, no control bytes) and a
  real Gregorian date; a truncated, over-long (>64 KiB field, >16 MiB document) or malformed
  file fails `std.Malformed`. 5 new tests.
- **TLA+ refund ledger model** (`WER-36`): `specs/weregild_refund.tla` with 5 configs
  (main 43 537 states / 1 814 distinct plus four mutants) asserting conservation, paid
  monotonicity, the refund bound, record append-only, per-invoice record consistency,
  failed-refund no-mutation and carried unapplied money. `tools/tla_refund.sh`,
  `docs/TLA_REFUND.md`, `proof/tla_refund.json`.
- **TLA+ lifecycle and numbering model** (`WER-04` / `WER-22`, from
  `tla/weregild-lifecycle`): `specs/weregild_lifecycle.tla`, 6 configs,
  `tools/tla_lifecycle.sh`, `docs/TLA_LIFECYCLE.md`, `proof/tla_lifecycle.json`; wired into
  `tools/ci.sh`, which is now an 18-step release gate.
- Totals after the merge: 806 tests, 39 invariants (31 T3, 31 proven, 29 hashed artifacts),
  API coverage 206/206, trap audit 174/174, SMT 35 files / 242 checks.

## Wave 79 — CLI refund journal on disk, and an SMT proof of the refund bounds

- **CLI `refund --out` / `--show`** (`WER-36`): `weregild refund … --out PATH` writes the
  refund journal through `weregild.store.save_refund_journal` and prints `refund journal:
  PATH`; `--show` reloads it through `load_refund_journal` and prints the first record's
  invoice, amount, reason and date. A write or read failure exits 1 with `refund error:` on
  stderr and leaves no partial file; `--show` without `--out` is refused. The CLI now
  depends on `weregild.store` and gains the `.Clock` capability the store needs. 4 new tests.
- **SMT proof of the refund bounds** (`WER-36`): `proof/smt/wer36_refund_bound.smt2`
  (QF_LIA, symbolic `gross`/`paid`/`amount`) proves four obligations — conservation
  `gross = paid' + outstanding'`, `0 <= paid' <= gross`, `paid' < paid`, and that an
  over-refund has no valid post-state. The suite is now `files=36 checks=246 failed=0`;
  `docs/SMT_PROOFS.md` §13, `docs/LIMITS.md` and the `inv.toml` WER-36 extra artifact updated.
- Totals after the merge: 810 tests, 39 invariants (31 T3, 31 proven, 29 hashed artifacts),
  API coverage 206/206, trap audit 174/174, SMT 36 files / 246 checks.
- **TLA+ usage idempotency model** (`WER-13`, from `tla/weregild-usage-idempotency`):
  `specs/weregild_usage_idempotency.tla` with 6 configs (main plus five mutants that violate
  `Inv`), `tools/tla_usage_idempotency.sh`, `docs/TLA_USAGE_IDEMPOTENCY.md`,
  `proof/tla_usage_idempotency.json`; the release gate is now 19 steps.

## Wave 80 — receivables ageing (WER-40), a CLI journal reader, and two more TLA models

- **Accounts-receivable ageing** (`WER-40`, new module `weregild.aging`):
  `AgingItem { invoice_number, due_date, gross_minor, paid_minor }`,
  `AgingBucket { label, count, outstanding_minor }`, `AgingReport { as_of, buckets,
  total_minor }`, `days_past_due(due_date, as_of)` (whole proleptic-Gregorian days, negative
  when the due date is in the future) and `aging(items, as_of)`. Buckets: `current` (days ≤ 0,
  including future due dates), `1-30`, `31-60`, `61-90`, `90+` (day 90 lands in `61-90`);
  outstanding is `gross - paid`, a negative or paid-above-gross item and a bad date fail
  `std.Malformed`, and the bucket sums equal `total_minor`. 5 test groups / 70 assertions,
  `proof/wer40_aging.json`, registry now 40 invariants.
- **CLI `journal` reader** (`WER-36`): `weregild journal --path PATH` loads a refund journal
  read-only and prints its settlements, unapplied money and records, exiting 1 with
  `journal error:` on a missing, corrupt or wrong-currency file. 13 more adversarial CLI
  cases (80 total).
- **TLA+ audit-chain model** (`WER-05`, from `tla/weregild-audit-chain`) and the
  `tla/tlc-precedence` fix that makes the vendored `tools/tla/tlc.sh` win over `PATH`; the
  release gate is now 20 steps with eight TLA+ models.
- Totals after the merge: 817 tests, 40 invariants (32 T3, 32 proven, 30 hashed artifacts),
  API coverage 208/208, trap audit 188/188, SMT 36 files / 246 checks.

## Wave 80b — Blood 0.0.29 migration, allocation TLA model, review nits

- **Toolchain migrated to Blood 0.0.29**: the `workspace.blood` pin, `package.lock` (config,
  decimal, merkle, pdf, toml, verify refreshed), `glotte` moved to v0.9.1 (v0.8/v0.9.0 call
  the removed `decimal.Decimal.div_with`/`mul_with`), the CI workflow and `tools/ci.sh`
  install 0.0.29, and every documented pin says 0.0.29. `FxRate.eur_per_unit` now calls
  `decimal.Decimal.checked_div(ONE, per_eur, .HalfEven)`. `blood check`, `blood lint` (0
  findings — the new `too_many_params` / `bool_param_flag` rules flag nothing in this repo),
  and the 817-test suite all pass on 0.0.29.
- **TLA+ allocation model** (`WER-07`, from `tla/weregild-allocation`):
  `specs/weregild_allocation.tla`, 8 mutants, `tools/tla_allocation.sh`,
  `docs/TLA_ALLOCATION.md`, `proof/tla_allocation.json`; the release gate is now 21 steps
  with nine TLA+ models.
- **Wave-80 review nits**: `aging` documents that duplicate invoice numbers are counted
  twice and that bucket accumulation traps on overflow past `i64::MAX`, and
  `tools/tla_audit_chain.sh` prefers the vendored `tools/tla/tlc.sh` over `PATH` like the
  other gate scripts.

## Wave 81 — ageing on the wire and on the CLI, bucket-conservation SMT, VAT-table TLA

- **Ageing wire JSON** (`WER-40`): `wire.encode_aging_report` / `wire.decode_aging_report` with
  the shape `{"as_of":"YYYY-MM-DD","buckets":[{"label":"current","count":1,
  "outstanding_minor":10000},…],"total_minor":20000}` (five buckets, fixed order). The
  decoder refuses a bucket sum that differs from `total_minor`, an unknown, duplicate or
  reordered label, a wrong bucket count, a negative count or outstanding, a bad date and
  missing or extra fields. 4 new tests.
- **CLI `aging`** (`WER-40`): `weregild aging --csv PATH --as-of YYYY-MM-DD [--json]` reads
  `invoice,due_date,gross,paid` rows (optional exact header, blank lines skipped) and prints
  one line per bucket plus a total, or the JSON report with `--json`; a malformed row, date or
  amount exits 1 with `aging error:` on stderr. 5 new tests, 8 more adversarial CLI cases
  (88 total).
- **SMT ageing bound** (`WER-40`): `proof/smt/wer40_aging_bound.smt2` proves six obligations
  (bucket totals sum to `total_minor`, each bucket equals its assigned items, item
  outstanding is non-negative, the bucket thresholds are total and partition the integers,
  `90+` iff days ≥ 91, contributions sum to the item outstanding). Suite `files=37
  checks=252 failed=0`.
- **TLA+ VAT table model** (`WER-11`, from `tla/weregild-vat-table`): 11 configs,
  `tools/tla_vat.sh`, `docs/TLA_VAT.md`, `proof/tla_vat.json`; the release gate is now 22
  steps with ten TLA+ models.
- Totals after the merge: 828 tests, 40 invariants (32 T3, 32 proven, 30 hashed artifacts),
  API coverage 210/210, trap audit 188/188, SMT 37 files / 252 checks, G0 69 files.
- **TLA+ proration bounds model** (`WER-12`, from `tla/weregild-proration`): 7 configs,
  `tools/tla_proration.sh`, `docs/TLA_PRORATION.md`, `proof/tla_proration.json`; the release
  gate is now 23 steps with eleven TLA+ models.

## Wave 82 — settlement journal wire format, fee-bound SMT, store-lock and trace TLA

- **Reconciliation wire JSON** (`WER-34`, `WER-38`, `WER-15`):
  `wire.encode_reconciliation` / `wire.decode_reconciliation` with the shape
  `{"settlements":[{"number","gross_minor","paid_minor","outstanding_minor"}],"unapplied_minor"}`
  (`fails { std.json.Bad, std.Malformed }`). The decoder refuses an empty or duplicate
  invoice number, a negative gross, paid or unapplied amount, `paid > gross`, an
  `outstanding` that is not `gross - paid`, a missing or extra field, a wrong type and a
  document over 4 MiB. 6 new tests (`wire_recon_tests.blood`).
- **SMT fee bound** (`WER-38`): `proof/smt/wer38_fee_bound.smt2` (QF_NIA because `bps * A` is
  a symbolic product) proves six obligations — `0 <= F <= A`, net + fee = payment, `net > 0`
  iff `F < A`, a rate above 10 000 bps cannot keep the net positive, a zero rate is the
  identity and the rounded fee is monotone in the rate across the common roundings. Suite
  `files=38 checks=258 failed=0`.
- **TLA+ store-lock model** (`WER-39`, 7 configs) and the **trace-replay kit**
  (`specs/trace.map` plus `tools/tla/trace.sh` and `trace2blood.py`); the release gate is now
  24 steps with twelve TLA+ models. The WER-34 registry entry now lists
  `specs/weregild_settlement.tla` alongside its proof artifact.
- Totals after the merge: 835 tests, 40 invariants (32 T3, 32 proven, 30 hashed artifacts),
  API coverage 212/212, trap audit 188/188, SMT 38 files / 258 checks, G0 70 files.
- Review fix: `decode_reconciliation` now checks duplicate invoice numbers through a
  `std.Set<str>` instead of a nested scan, so a 20 000-settlement journal decodes in linear
  time (a large-journal regression test was added). TLA+ ageing-buckets model merged
  (`WER-40`, 7 configs); the release gate is now 25 steps with thirteen TLA+ models.
- TLA+ fee-settlement model merged (`WER-38`, 8 configs; `docs/TLA_FEE.md`); the release
  gate is now 26 steps with fourteen TLA+ models.
- TLA+ cross-currency settlement model merged (`WER-37`, 8 configs; `docs/TLA_FX_SETTLE.md`),
  and the STATUS TLA table rebuilt so each model appears once; the release gate is now 27
  steps with fifteen TLA+ models.

## Wave 83 — customer statement document, converted-cascade SMT bound

- **Statement** (`WER-34`, `WER-40`, `weregild.billing`): `StatementDoc { customer, as_of,
  currency, lines, totals }`, `statement_doc(customer, recon, report, cur)`,
  `statement_text(doc)` and `render_statement(doc)`. One line per settlement (invoice, gross,
  paid, outstanding), a bucket section from the ageing report and the unreconciled amount;
  customer and invoice text is escaped for the PDF text layer, control characters and
  over-long fields fail `std.Malformed`, and a paginated PDF is produced through the new
  `pdf.text_pages` (32 rows per page). 9 new tests.
- **CLI `statement`**: `weregild statement --csv aging.csv --as-of DATE --customer NAME
  [--out PATH]` prints the text or writes the PDF; 12 more adversarial CLI cases (100 total).
- **SMT converted cascade** (`WER-37` with `WER-34`):
  `proof/smt/wer37_converted_cascade.smt2` proves five obligations — applied never exceeds the
  converted payments, `0 <= paid_i <= gross_i`, leftover = converted total − applied ≥ 0, a
  zero-or-negative conversion credits nothing, and no rounding residue
  (`sum(paid) + leftover = sum(P)`). Suite `files=39 checks=263 failed=0`.
- Totals after the merge: 845 tests, 40 invariants (32 T3, 32 proven, 30 hashed artifacts),
  API coverage 212/212, trap audit 188/188, SMT 39 files / 263 checks.
- TLA+ models merged: reconciliation journal (`WER-35`, 9 configs) and reconciliation matching
  (`WER-33`, 7 configs); the release gate is now 29 steps with seventeen TLA+ models.

## Wave 84 — statement JSON wire form and a rendering benchmark row

- **Statement wire codec** (`WER-34`, `WER-40`, `weregild.billing`):
  `encode_statement(doc)` / `decode_statement(json) fails { std.json.Bad, std.Malformed }` with
  `{"customer":"…","as_of":"YYYY-MM-DD","currency":"EUR","lines":[…],"totals":[…]}`. The
  decoder refuses an over-4-MiB document, an empty, control-bearing or over-200-byte customer,
  a control character in any line or total, a malformed `as_of`, an unknown currency code, a
  missing or extra field and a wrong type; the round trip and the re-encode are exact.
  10 new tests (`statement_wire_tests.blood`).
- **Benchmark row**: `bench_billing_render_statement` times `render_statement` on a
  two-invoice statement (`bench/baseline.json` 48 → 49 rows, `slo.toml` budget
  `budget_ns_billing_render_statement = 27568`).
- Totals after the merge: 855 tests, 40 invariants (32 T3, 32 proven, 30 hashed artifacts),
  API coverage 212/212, trap audit 188/188, SMT 39 files / 263 checks, 49 bench rows.

## Wave 85 — one currency table, payment-terms date arithmetic

- **Currency codes from one table** (`WER-03`, `WER-18`): `currency.known_code(code)` and
  `currency.minor_units_of(code)` read the 27 `Currency` markers through a single match arm
  per marker, so adding a currency is a marker plus one arm. `billing.statement_currency_ok`
  uses it, and the CLI's `known_currency` (the 14-code FX reference set) now derives from
  `FxTable.reference().lookup` instead of a hand-written list. 3 new tests.
- **Payment terms** (`WER-40`): `aging.add_days(date, days)` (signed proleptic-Gregorian day
  offset built on the existing calendar code; a result outside year 1..9999 fails
  `std.Malformed`) and `aging.due_date(issue_date, terms_days)`. 4 new test blocks covering
  month-end, leap-day and year-end shifts, negative offsets, a 400-year round trip against
  `days_past_due` and out-of-range refusals.
- Totals after the merge: 862 tests, 40 invariants (32 T3, 32 proven, 30 hashed artifacts),
  API coverage 216/216, trap audit 199/199, SMT 39 files / 263 checks, 49 bench rows, G0 71
  files.

## Wave 86 — statement store persistence and a CLI `statement --json`

- **Statement store** (`WER-26`, `WER-34`, `WER-40`, `weregild.store`): the `@statement`
  section (`WEREGILD-STORE\t1`, `@statement`, one line of the statement JSON) with
  `save_statement`, `load_statement` and `save_statement_locked`, written through the durable
  atomic write and read back through `decode_statement`, so a truncated, non-JSON, extra-field
  or wrong-currency document fails `std.Malformed`. `weregild.store` gains the
  `weregild.billing` dependency. 4 new tests.
- **CLI `statement --json`**: prints `encode_statement(doc)` instead of the text form;
  `--out` takes precedence and still writes the PDF. Two more adversarial CLI cases (102
  total) and a fix so the `--out` confirmation no longer truncates long paths.
- Totals after the merge: 869 tests, 40 invariants (32 T3, 32 proven, 30 hashed artifacts),
  API coverage 216/216, trap audit 199/199, SMT 39 files / 263 checks, 49 bench rows.

## Wave 87 — fee schedule at settlement and a statement-store benchmark row

- **Fee schedule** (`WER-38`, `weregild.reconcile`): `FeeSchedule { bps, floor_minor }` and
  `settle_scheduled(payments, invoices, schedule, rounding, cur)` — per payment the fee is
  the larger of the basis-point charge (rounded once into the currency's minor unit) and the
  floor; the net is applied with the WER-34 rules. `bps > 10000`, a negative floor and a
  payment absorbed by the fee all fail `std.Malformed`; `bps 0 / floor 0` settles exactly like
  `settle`. 5 new tests; `docs/LIMITS.md` now says an absolute/floor schedule is bundled while
  per-payment fee recording in the journal is still absent.
- **Benchmark**: `bench_store_statement_roundtrip` times a `save_statement` + `load_statement`
  pair over MemFs; `bench/baseline.json` 49 → 50 rows and
  `budget_ns_store_statement_roundtrip = 126592`.
- Totals after the merge: 874 tests, 40 invariants (32 T3, 32 proven, 30 hashed artifacts),
  API coverage 217/217, trap audit 203/203, SMT 39 files / 263 checks, 50 bench rows.

## Wave 88 — the fee recorded per settlement, benchmark baselines refreshed

- **Fee ledger** (`WER-38`, `weregild.reconcile`): `FeeRecord { invoice_number, fee_minor }`,
  `SettledJournal { reconciliation, fees }` and `settle_fees(payments, invoices, schedule,
  rounding, cur)`. A payment that reaches at least one settlement has its whole fee split
  across the settlements it touched in application order (`floor(F * a_i / A)` on the applied
  net amounts, the leftover handed one minor each to the first settlements) so the fee sum is
  penny-exact; an unapplied payment records nothing. Persisted through the new `@settled`
  section (`save_settled_journal`, `load_settled_journal`, `save_settled_journal_locked`),
  whose loader re-validates every settlement, rejects a negative fee, a duplicate fee invoice
  or a fee naming an unknown invoice. 10 new tests.
- **Benchmark baselines**: the three instruction-count alerts after the 0.0.29 migration were
  baseline drift, not a regression (neither hot path changed since the capture); the
  `bench_money_format`, `bench_usage_ingest` and `bench_usage_rate` inst baselines were
  refreshed (568.64→603.38, 162.22→185.56, 859.90→893.50) and a full compare now exits 0.
- **Two more TLA+ models**: invoice numbering (`WER-22`, 9 configs) and credit conservation
  (`WER-29`, 7 configs); the release gate is now 31 steps with `--with-cli` (32 with `--with-bench`) and nineteen TLA+ models.
- Totals after the merge: 884 tests, 40 invariants (32 T3, 32 proven, 30 hashed artifacts),
  API coverage 218/218, trap audit 232/232, SMT 39 files / 263 checks, 50 bench rows, G0 72
  files.

## Wave 89 — settlement statement with a fee column, and the fee-split SMT proof

- **Settlement statement** (`WER-38`, `WER-34`, `weregild.billing`):
  `settlement_statement_text(journal)` prints one line per settlement with invoice, gross,
  paid, outstanding and the fee recorded for it (zero when none), then totals and the
  unapplied amount; running totals saturate at the `i64` bounds instead of trapping. CLI
  `weregild settlement --journal PATH [--out PATH]` loads the `@settled` journal and prints
  or writes the statement, exiting 1 with `settlement error:` on a missing or corrupt file.
  9 new tests, 7 more adversarial CLI cases (109 total).
- **SMT fee-split proof** (`WER-38`): `proof/smt/wer38_fee_split.smt2` (QF_NIA) proves six
  obligations — shares never exceed the fee, the leftover is at most two minor units with
  `A·L = r1+r2+r3` and the first-L top-up closes the sum exactly, zero amounts get zero
  shares, the rule forces `A > 0`, and a one-minor fee lands on the first settlement only.
  Suite `files=40 checks=269 failed=0`.
- **TLA+ money-scale model** (`WER-18`, from `tla/weregild-money-scale`): 7 configs; the
  release gate is now 33 steps with twenty-one TLA+ models.
- Totals after the merge: 893 tests, 40 invariants (32 T3, 32 proven, 30 hashed artifacts),
  API coverage 218/218, trap audit 232/232, SMT 40 files / 269 checks, 50 bench rows.

## Wave 90 — settled-journal JSON wire codec and a settlement-statement benchmark row

- **Settled journal wire** (`WER-34`, `WER-38`, `weregild.wire`):
  `encode_settled_journal` / `decode_settled_journal` with
  `{"settlements":[…],"unapplied_minor":0,"fees":[{"invoice_number","fee_minor"}]}`. The
  decoder applies the reconciliation rules (unique non-empty numbers, `0 <= paid <= gross`,
  `outstanding == gross - paid`, `unapplied >= 0`), refuses a negative fee, an empty or
  duplicate fee invoice, a fee naming an invoice absent from the settlements, missing/extra
  fields, wrong types and documents over 4 MiB, and keeps the duplicate check linear
  (`std.Set<str>`). 8 new tests including a 20 000-settlement linear-time case.
- **Benchmark**: `bench_billing_settlement_statement` times
  `settlement_statement_text`; baseline 50 → 51 rows, `budget_ns_billing_settlement_statement
  = 4826`.
- **TLA+ cycle-geometry model** (`WER-24`, 8 configs) merged; the release gate is now 34
  steps with twenty-two TLA+ models.
- Totals after the merge: 901 tests, 40 invariants (32 T3, 32 proven, 30 hashed artifacts),
  API coverage 220/220, trap audit 232/232, SMT 40 files / 269 checks, 51 bench rows, G0 73
  files.

## Wave 91 — wire schema version, documentation consistency sweep, three more TLA models

- **Wire schema version** (`WER-15`, `WER-34`, `WER-38`, `WER-40`): the newest JSON documents
  — the ageing report, the reconciliation, the settled journal and the statement — now carry
  `"schema":1` as their first field, and their decoders refuse a missing field, a
  non-integer value or an unknown version with `std.Malformed`. This is a breaking wire
  change (documents without the field are refused); `docs/LIMITS.md` §12 and
  `docs/SECURITY.md` now say the field pins the field set and order, not integrity.
- **Documentation consistency sweep**: stale pin references (`glotte v0.4.0` → `v0.9.1`,
  `v0.8.0`, aorte, Blood pins), stale public-function counts (179 → 220), limit statements
  that later waves closed (fsync, locked writers, per-settlement fees, refund records,
  statement persistence) and the security threat table were brought in line with the tree.
- **TLA+ models**: wire round-trip (`WER-15`, 7 configs), Money.parse totality (`WER-08`,
  7 configs) and locale parsing (`WER-32`, 7 configs); the release gate is now 39 steps with
  twenty-eight TLA+ models.
- Totals after the merge: 905 tests, 40 invariants (32 T3, 32 proven, 30 hashed artifacts),
  API coverage 220/220, trap audit 232/232, SMT 40 files / 269 checks, 51 bench rows.
- **TLA+ models merged**: single-rounding money (WER-06, 7 configs), credit numbering and
  idempotency (WER-30, 7 configs) and e-invoice XML (WER-31, 15 configs); the release gate is
  now 42 steps with thirty-one TLA+ models.

## Wave 92 — schema version on every wire document, fresh-clone verification, six more TLA models

- **Schema on the remaining codecs** (`WER-15`): the nine older wire documents (money, line
  item, totals, invoice, book, credit note, credit ledger, usage event, audit entry) now
  carry `"schema":1` first as well, embedded documents included, and their decoders refuse a
  missing field, a string, 0, −1 or 2. Hand-built JSON in the tests and the golden strings in
  `docs/GOLDENS.md` and the CLI adversarial table were updated. 2 new tests.
- **Fresh-clone verification**: a clean `git clone` of `main` passes check, lint, the 905-test
  suite (at the time), the four gates, `sh proof/smt/run.sh` (40/269) and a TLA gate, resolving
  dependencies from `package.lock` with no worktree cache; 675 tracked files, every path
  referenced by `tools/ci.sh` present. One header-comment fix in `tools/tla_settlement.sh`.
- **TLA+ models merged**: money addition laws (WER-27, 8 configs), currency separation (WER-03,
  7), locale money formatting (WER-21, 7), invoice totals conservation (WER-01, 7), FX single
  rounding (WER-14, 7) and audit anchor (WER-28, 9). The gate wires two of the earlier models
  that were missing (`tla_locale_parse.sh`, `tla_money_format.sh`) and is now 49 steps with
  thirty-seven TLA+ models.
- Totals after the merge: 907 tests, 40 invariants (32 T3, 32 proven, 30 hashed artifacts),
  API coverage 220/220, trap audit 232/232, SMT 40 files / 269 checks, 51 bench rows.

## Wave 93 — release-readiness sweep

- `docs/RELEASE_CHECKLIST.md` and `docs/RELEASE.md` now match the tree: 30 hashed
  artifacts, 37 TLA+ models behind the 49-step gate, 109/109 CLI adversarial cases,
  10 workspace members, the `glotte` pin at `v0.9.1`, and one command that runs the whole
  gate (`bash tools/ci.sh --with-cli`).
- Recorded the tag drift in both documents: `v0.1.0` was cut on 2026-12-28 at `6b95318`
  (28 invariants, 683 tests, no TLA+ model), 247 commits behind `main`. The publish steps
  now describe the real state — a private repository with `main` and `v0.1.0` pushed, no
  GitHub release object — and recommend a fresh `v0.1.1` tag on `main`.
- No library or test code changed; `--doc-counts`, `check` and `lint` re-verified.

## Wave 94 — statement ingest reads the CSV dialects EU banks actually export

- `weregild.parse_payments` (`WER-33`) now sniffs the field separator from the first
  non-blank row — comma, semicolon or tab, whichever splits it into three fields — so a
  semicolon export carrying comma decimals (`2026-01-05;1 234,56;INV-1` under `fr-FR`)
  reads like a comma-delimited one. Fields may be RFC 4180 double-quoted with `""` for a
  literal quote (`"INV-1, part 2"`), and the leading header row may name `date`, `amount`
  and `reference` in any order (case-insensitive), which maps the columns; a row without a
  header still reads positionally. A quote inside an unquoted field, an unterminated
  quote, junk after a closing quote, or a row that no separator splits into three fields
  fails `std.Malformed`.
- 1 new test (907 → 908) covering quoted fields, semicolon and tab dialects, reordered and
  upper-case headers and the new refusal cases; the two existing refusal cases that
  asserted quotes were rejected now assert the quoted value. 2 allowlisted `Bytes.to_str`
  fallbacks in `reconcile.rc_split_row` (232 → 237 trap sites).
- Docs: `docs/API.md`, `docs/LIMITS.md` §16 (what ingest still does not do),
  `docs/TRAP_AUDIT.md`, `proof/INV_MAP.md` (908 tests), and the quoted counts in the six
  gated documents.

## Wave 95 — a caller-supplied FX rate table

- **`FxTable.custom(date, rates)`** (new, `WER-14`): a rate table of the caller's own,
  replacing the bundled ECB-style snapshot, so a currency outside the bundled fourteen
  (AUD, for example) or a real dated rate series converts through every function that takes
  an `FxTable` (`to_target`, `to_eur`, `eur_to`, `settle_converted`, `settle_converted_dated`).
  The table validates 1..=64 rates: three ASCII capital letters per code, a positive
  `per_eur`, distinct codes — an empty table, a bad code, a non-positive rate or a duplicate
  fails `std.Malformed`. **`FxTable.is_custom`** reports which rate set a table carries.
- `FxTable` now carries its rate set (`Vec<FxRate>`), so `FxTable.lookup` reads the caller's
  rates when the table is custom and the bundled snapshot otherwise; `reference()` and
  `from_date()` are unchanged in behaviour.
- 2 new tests (908 → 910): an AUD conversion through a custom table with a round trip, and
  the refusal cases. 2 API entries (220 → 222), 6 allowlisted trap sites (237 → 243).
- Docs: `docs/API.md` (fx section), `docs/LIMITS.md` §9 (custom table lifts the
  bundled-fourteen limit; still no rate feed, no triangulation beyond the EUR cross),
  `proof/API_COVERAGE.md`, `docs/TRAP_AUDIT.md` and the quoted counts.

## Wave 96 — as-of FX rate selection between dated tables

- **`FxTable.as_of(tables, date)`** (new, `WER-14`): the table whose date is the latest one
  not after `date` — `YYYY-MM-DD` strings comparing bytewise — or `None` when the list is
  empty or every table is later; on a tie the last table in the list wins.
- **`settle_converted_as_of(payments, invoices, tables, rounding, cur)`** (new, `WER-37`):
  like `settle_converted_dated`, but each payment converts through the newest table dated on
  or before that payment's own date, so a caller-supplied date series (now possible with
  `FxTable.custom`) needs no exact-date match. A payment older than every table or an empty
  table list fails `std.Malformed`.
- 3 new tests (910 → 913): as-of selection over two custom dated tables, the refusals
  (payment before every table, empty list), and `FxTable.as_of` boundary/tie behaviour.
  2 API entries (222 → 224), 6 allowlisted trap sites (243 → 249).
- Docs: `docs/API.md`, `docs/LIMITS.md` §16, `proof/API_COVERAGE.md`, `docs/TRAP_AUDIT.md`
  and the quoted counts.

## Wave 97 — the statement and the ageing report must agree, and one invoice ages once

- **Statement consistency** (`WER-34`, `WER-40`): `statement_doc` now refuses with
  `std.Malformed` when the settlements' outstanding total differs from the ageing report's
  `total_minor`, closing the documented gap where a statement could print settlement rows
  and ageing buckets that disagree on the balance.
- **One invoice ages once** (`WER-40`): `aging` refuses a duplicate `invoice_number` instead
  of ageing the same invoice twice.
- 1 new test (913 → 914): the statement refuses an under- and an over-stated report and
  accepts the matching pair; the ageing refusal test gained the duplicate case; the
  pagination fixture now carries a matching report. 1 allowlisted trap site (249 → 250).
- Docs: `docs/API.md`, `docs/LIMITS.md` (Waves 80 and 83 notes), `proof/INV_MAP.md`,
  `docs/TRAP_AUDIT.md` and the quoted counts.

## Wave 98 — ageing CSV ingest in the library

- **`weregild.parse_aging_items(text, locale_tag, cur)`** (new, `WER-40`, `WER-33`): reads an
  ageing extract as four-column `invoice,due_date,gross,paid` rows with the same dialect
  rules as `parse_payments` — a separator sniffed from the first non-blank row (comma,
  semicolon or tab), RFC 4180 double-quoted fields and a header naming the four columns in
  any order (case-insensitive). Before this, the only ageing CSV reader lived privately in
  the `weregild aging` CLI, so library callers had to rebuild `AgingItem` values by hand.
  A blank invoice number, a malformed due date, a negative or unparseable amount, `paid`
  above `gross`, a stray or unterminated quote and a wrong field count fail the declared
  error.
- 1 new test (914 → 915): header mapping, reordered `paid;gross;due_date;invoice` under
  `fr-FR` with a quoted semicolon invoice, a tab row without a header, an empty and a
  header-only file, and seven refused inputs. 1 API entry (224 → 225), 9 allowlisted trap
  sites (250 → 259).
- Docs: `docs/API.md`, `docs/LIMITS.md`, `proof/API_COVERAGE.md`, `docs/TRAP_AUDIT.md`,
  `proof/INV_MAP.md` and the quoted counts.

## Wave 99 — the CLI reads ageing CSVs through the library parser

- `weregild aging --csv` and `weregild statement --csv` now read the ageing extract through
  `weregild.parse_aging_items`, so the CLI accepts the same dialects the library does: a
  comma, semicolon or tab separator sniffed from the first non-blank row, RFC 4180 quoted
  fields (`"INV,1"`) and a header naming the columns in any order. The status quo was a
  comma-only private reader that silently rejected a bank export.
- When the reader refuses a row, a comma-way classifier still names the diagnostic (`bad
  row`, `bad date`, `bad amount`) so the stderr message is unchanged for comma files.
- 1 new test (915 → 916): semicolon, quoted and reordered-header ageing CSVs through the CLI
  helper. Docs: `docs/LIMITS.md`, CHANGELOG and the quoted counts.

## Wave 100 — UBL 2.1 VAT breakdown per rate

- `weregild.einvoice.to_ubl` now emits the EN 16931 VAT breakdown group inside the tax
  total: one `cac:TaxSubtotal` per VAT rate in ascending rate order, each with
  `cbc:TaxableAmount` (the summed line nets for that rate), `cbc:TaxAmount` (the summed
  line VAT for that rate) and a `cac:TaxCategory` carrying `cbc:ID` `S` and the percent.
  Every `cac:InvoiceLine` now also carries `<cbc:ID>S</cbc:ID>` in its
  `cac:ClassifiedTaxCategory` — both were missing from the document the e-invoice export
  produced, which is a conformance gap for EN 16931 (BG-23) and for UBL's mandatory
  TaxCategory identifier.
- 1 new test (916 → 917): the two-rate fixture asserts both subtotal rows, their counts and
  ascending order, and the category id in both line categories. 6 allowlisted trap sites
  (259 → 265); no new public API.

## Wave 101 — UBL 2.1 CreditNote export

- **`weregild.einvoice.to_ubl_credit_note(note, seller, buyer, issue_date)`** (new, `WER-31`):
  renders a credit note as the UBL 2.1 `CreditNote` document EN 16931 expects — document id,
  issue date, currency, the referenced invoice in `cac:BillingReference`, the supplier and
  customer parties, the tax total with one `cac:TaxSubtotal` per VAT rate in ascending
  order, legal monetary totals and one `cac:CreditNoteLine` per credited line
  (`cbc:CreditedQuantity`, `cbc:ID` `S` in its tax category). Before this the e-invoice
  export only handled invoices.
- The VAT-breakdown emitter is shared with `to_ubl` (`push_vat_subtotals`), so both
  documents carry the same checked per-rate sums.
- 2 new tests (918 → 920): the credit note document, its VAT breakdown and replay
  determinism, plus the empty-note and malformed-date refusals. 1 API entry
  (225 → 226).
- Docs: `docs/API.md`, `proof/API_COVERAGE.md`, `proof/INV_MAP.md` and the quoted counts.

## Wave 102 — the invoice and credit-note PDFs print the VAT breakdown

- The PDF document structs (`weregild.pdf.InvoiceDoc`, `CreditNoteDoc`) carry a new
  `vat_rows: Vec<str>` field (default empty, so existing callers are unaffected), and the
  layout prints those rows between the tax line and the total, one per VAT rate:
  `VAT 20.00%: base EUR 100.00, tax EUR 20.00`. `weregild.billing.invoice_doc` and
  `credit_note_doc` fill them from the invoice lines (ascending rate order, checked sums
  that fail `std.Overflow` rather than trapping), so an EU invoice PDF now shows the
  per-rate breakdown the directive expects instead of a single tax figure.
- 1 new test (920 → 921): a two-rate invoice document with both rows in ascending order, a
  credit-note document with its row, and the row present in the rendered PDF bytes.
