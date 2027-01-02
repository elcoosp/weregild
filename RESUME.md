# weregild — RESUME (read this first after the machine is back)

Local project at `~/Documents/Repos/weregild`, remote `origin` =
`https://github.com/elcoosp/weregild` (PUBLIC since 2027-01-01; still no PRs or issues — Louis pushes).
Toolchain: `export PATH="$HOME/.blood/bin:$PATH"` (Blood 0.0.30); z3 at `/opt/homebrew/bin/z3`.

## Where we are

- HEAD: `main` at wave 102 + release 0.1.1; tag `v0.1.1` at `47ba53c`, repository
  **public** since 2027-01-01, GitHub release v0.1.1 published. Ten workspace members: `weregild`, `weregild.model`,
  `weregild.bench`, `weregild.gates`, `weregild.pdf`, `weregild.cli`, `weregild.billing`,
  `weregild.store`, `weregild.fuzz`, `examples`.
- Registry: `inv.toml` 40 invariants (WER-01..WER-40). 922 tests, 226/226 API coverage,
  265 trap sites allowlisted, z3 SMT 40 files / 269 checks unsat, 51 bench rows.

## Gate (wave 90, `tools/ci.sh` runs the same steps; last full run: 53 steps PASS with `--with-cli`)

```
blood check            -> ok
blood lint             -> 0 findings
blood test             -> 939 passed, 0 failed
blood run weregild.gates.main -- weregild                     -> G0 no-float OK (74 files)
blood run weregild.gates.main -- --inv-map <9 members>        -> OK (939 tests scanned)
blood run weregild.gates.main -- --api-coverage weregild      -> OK (228/228)
blood run weregild.gates.main -- --trap-audit                 -> OK (295 sites, 295 allowlisted)
blood run weregild.gates.main -- --doc-counts                 -> OK (quoted counts match the tree)
sh proof/smt/run.sh                                           -> files=41 checks=275 failed=0
bash tools/cli_adversarial.sh <cli-binary>                    -> 198 passed, 0 failed
```

Use an isolated db dir per lane: `blood --db /tmp/wg-<lane>-db ...`.

## Rules that keep it honest

- A hot-path change is accepted on an interleaved A/B/B/A pair (`git stash` between arms),
  never on a single before/after run; instruction counts and allocations are load-independent,
  wall-clock ns on this shared host are not publishable unless load < 8.
- Every wave is blind-reviewed by a subagent that did not write it; only a live repro blocks.
- The doc-counts gate (`--doc-counts`) fails when a count quoted in `README.md` or `CLAIMS.md`
  drifts from the tree. Update the quoted number or the tree, never the gate's expectations.

## What is in the tree from the overnight waves (26–52)

- Toolchain 0.0.26 migration (now 0.0.30); `Money.add` signed-magnitude fast path; `payload_digest` stack
  buffer; store `esc`/`unesc` fast paths, tab-scan row parsing, consumed rows, direct buffer
  writes; PDF `clip_text`/`push_escaped_text` fast paths; shared `line_item_row`; wire path
  proven to sit at the std JSON codec floor (`bench/wire_profile.sh`).
- `bench/baseline.json` refreshed twice (51 rows); its `median_ns` columns are loaded values.
- Defects fixed: `InvoiceBook.next_number` overflow at the `u64` ceiling (now fails
  `std.Overflow`), store loaders now enforce the 64 KiB field bound, `billing.run` no longer
  mutates the caller's book on a failed run, CLI `fx` single rounding and negative-amount
  check, `pdf.page_count_for_rows`/`text_width` overflow guards, reference model and gate
  tokenizer totality. Details per wave in `CHANGELOG.md` and `docs/PERF.md`.

## Wave 105 — UBL 2.1 import (WER-41)

`weregild.einvoice.parse_ubl` and `parse_ubl_credit_note` read the document shape the
export writes back into issued domain types (`ImportedInvoice` / `ImportedCreditNote` with
the parties and the issue date the domain types do not carry). A hand-written XML reader
(single pass, byte-scanned, 16-level stack, 100000-element and 4 MiB caps) reads the id,
date, currency, both parties, the lines and the declared totals; every amount, VAT rate
text, VAT breakdown row and line net is checked against the exact line arithmetic and
anything the model cannot carry fails a declared `UblError` (17 variants, `NoLines` and
`AmountMismatch` included). 6 test blocks / 85 assertions, one z3 proof
(`proof/smt/wer41_ubl_import.smt2`, 6 checks), tests 928, invariants 41 (T3 33, proven 33),
API 228, trap sites 295, SMT 41 files / 275 checks. Limits: `docs/LIMITS.md` §"Wave 105",
tokenizer totality hole H-11.

## Wave 106 — `weregild einvoice-import` (WER-41)

`weregild einvoice-import --file PATH [--json] [--out PATH]` reads a UBL 2.1 `Invoice` or
`CreditNote` and prints a summary line or the wire JSON (`encode_invoice` /
`encode_credit_note`); every `UblError` prints an `einvoice-import error:` line and exits 1.
3 CLI tests in `weregild.cli/cli_einvoice_import_tests.blood` (summary text, wire JSON
round trip through `decode_invoice` / `decode_credit_note`, nine refusal cases), tests 931.

## Wave 107 — `einvoice-import --save` (WER-41) on Blood 0.0.30

`weregild einvoice-import --file PATH --save PATH` writes the imported invoice into a
`weregild.store` invoice file (`save_invoice`, atomic durable write) and prints
`saved invoice INV-… to PATH`; it takes precedence over the printed summary/JSON. A
`CreditNote` document and an unwritable path are refused (`einvoice-import error:` + exit 1).
4 CLI tests, 3 new adversarial cases (117/117), tests 932. First wave on Blood 0.0.30.

## Wave 108 — `store-save-invoice` / `store-show-invoice` (WER-41, WER-26)

`weregild store-save-invoice --ubl PATH --out PATH` writes a UBL 2.1 invoice document into a
`weregild.store` invoice file; `weregild store-show-invoice --file PATH [--json] [--out PATH]`
reads it back with `weregild.store.load_invoice` and prints the summary line (id, status,
currency, line count, exact totals) or the wire JSON. 5 CLI tests, 8 new adversarial cases
(125/125), tests 933.

## Wave 109 — credit note persistence: `@note` store section (WER-26, WER-41)

`weregild.store.save_credit_note` / `load_credit_note` write and read a `@note` section
(number, credited invoice number, status, lines in the `@invoice` line-row shape); the CLI
gains `store-save-credit-note --ubl PATH --out PATH` and `store-show-credit-note --file PATH
[--json] [--out PATH]`. 3 tests (2 store, 1 CLI), 8 new adversarial cases (133/133), tests 936.

## Wave 110 — `store-import-invoice`: adopt a UBL invoice into a store book (WER-41, WER-26, WER-02)

`weregild store-import-invoice --ubl PATH --book PATH` parses the UBL invoice and adopts it
as the book's current invoice: an existing book keeps its sequence counter and applied-key
journal (`InvoiceBook.rebind`), a fresh path starts `InvoiceBook.new`; the book is written
with `save_book` and the command prints `book: adopted INV-… sequence=N applied=M in PATH`.
1 CLI test, 6 new adversarial cases (139/139), tests 937.

## Wave 111 — `audit-verify`: the CLI reads and verifies a stored audit chain (WER-05, WER-26)

`weregild audit-verify --file PATH` re-derives the chain from the stored payloads through
`weregild.store.load_audit_checked` and prints `audit: entries=N payloads=M verified=true
head=<64 hex>` (`head=none` for an empty chain); a tampered chain, a file without an audit
section and a missing/unreadable file exit 1 with an `audit-verify error:` line.
1 CLI test, 3 new adversarial cases (142/142), tests 938.

## Wave 112 — `usage-rate`: the usage-rating CLI surface (WER-13, WER-23)

`weregild usage-rate --events PATH [--metric M] [--tiers up_to:price,...] [--mode
graduated|volume] [--from T] [--to T]` reads one wire usage event per line
(`weregild.wire.decode_usage_event`), ingests them into a `UsageLedger` (duplicates counted,
a conflicting id refused) and rates the metric over the window with `UsageLedger.rollup`,
printing the counts, quantity, per-tier lines and charge. 1 CLI test, 14 new adversarial
cases (156/156), tests 940.

## Wave 113 — `usage-invoice`: rate usage and issue the invoice (WER-13, WER-23)

`weregild usage-invoice --events PATH [--metric M] [--tiers up_to:price,...] [--mode
graduated|volume] [--number N] [--customer NAME] [--from T] [--to T] [--out PATH]` ingests the
wire usage events, rates the metric over the window, and issues one invoice through
`weregild.billing.run` whose single line is the rated charge (FR domestic, standard VAT);
`--out` saves it as a store invoice file. The ledger ingest is now shared with `usage-rate`
through `usage_ingest`. 1 CLI test, 10 new adversarial cases (166/166), tests 941.

## Wave 114 — `export-ubl`: store invoice to UBL 2.1 XML (WER-31, WER-26, WER-41)

`weregild export-ubl --file PATH [--seller ...] [--buyer ...] [--date YYYY-MM-DD] [--out PATH]`
loads a store invoice file and renders it with `weregild.einvoice.to_ubl`, printing the XML or
writing it to `--out`; the result is read back by `weregild einvoice-import --file`. Also fixes
`xe_unescape` in `weregild/einvoice.blood`, which split multi-byte UTF-8 characters byte by
byte and trapped the importer on a name like `Böhme & Söhne`. 2 new tests, 9 new adversarial
cases (175/175), tests 942.

## Wave 115 — `export-ubl-credit-note`: store credit note to UBL 2.1 CreditNote XML (WER-31, WER-26, WER-41)

`weregild export-ubl-credit-note --file PATH [--seller ...] [--buyer ...] [--date YYYY-MM-DD]
[--out PATH]` loads a store credit note file and renders it with
`weregild.einvoice.to_ubl_credit_note`, printing the XML or writing it to `--out`; the result
is read back by `weregild einvoice-import --file`. 1 CLI test, 6 new adversarial cases
(181/181), tests 943.

## Wave 116 — `audit-append`: extend a store audit chain from the CLI (WER-26)

`weregild audit-append --file PATH --payload TEXT` rebuilds the stored chain into an
`AuditLog`, appends the payload and writes it through `weregild.store.append_audit`, printing
the same summary line as `audit-verify`. It refuses a file that holds any section other than
the audit chain (the rewrite keeps only the audit section), a tampered chain and a payload too
large to store. 1 CLI test, 8 new adversarial cases (189/189), tests 944.

## Wave 117 — toolchain pin refresh + pin-drift guard in `--doc-counts`

Every recorded pin now carries the workspace toolchain (0.0.30): `inv.toml`, `slo.toml`,
`AGENTS.md` and the 39 `proof/tla_*.json` manifests. `--doc-counts` gained a pin-drift check
(`dc_pin_drift`) that fails when a manifest, `inv.toml`, `slo.toml` or `AGENTS.md` records a
different pin. Verified by flipping `proof/tla_cycle.json` back to 0.0.29 (gate FAIL) and
restoring it (gate OK). No new tests or adversarial cases.

## Wave 118 — `audit-append` under the store single-writer lock (WER-26)

`audit_append_output` now brackets its read-modify-write with `weregild.store.acquire_lock`
/ `release_lock` (`<file>.lock`), so a concurrent append refuses with
`audit-append error: the store file is locked by another writer` (exit 1, chain untouched)
instead of silently dropping a payload; the lock is released on success and on failure.
1 new assertion in the CLI test, 2 new adversarial cases (191/191), tests 944.

## Wave 119 — `store-show-book`: read a store book file from the CLI (WER-02, WER-22, WER-26)

`weregild store-show-book --file PATH [--json] [--out PATH]` loads a store book file and prints
its summary line (`current`, `status`, `seq`, `applied`, `lines`, `subtotal`, `tax`, `total`)
or its wire JSON (`weregild.wire.encode_book`). 1 CLI test, 7 new adversarial cases (198/198),
tests 945.

## Next candidates, in order of expected value

- `weregild.store` load: `bench_store_load_events_200` ~394k insts (200 events) — the per-event
  `unesc` clones are inherent to the owned API; the rest is `decimal.Decimal.parse`.
- `bench_pdf_render_invoice_128` ~155k insts — remaining cost is per-row text operators.
- `bench_wire_encode_invoice_1000` ~1.6M insts — at the std JSON codec floor (documented).
- A version bump and release note before any public push (the `v0.1.0` tag predates waves 26–52).
