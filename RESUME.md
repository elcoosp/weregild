# weregild — RESUME (read this first after the machine is back)

Local project at `~/Documents/Repos/weregild`, remote `origin` =
`https://github.com/elcoosp/weregild` (PRIVATE; no PRs, no issues, Louis pushes himself).
Toolchain: `export PATH="$HOME/.blood/bin:$PATH"` (Blood 0.0.29); z3 at `/opt/homebrew/bin/z3`.

## Where we are

- HEAD: `main` at wave 90 (settled-journal wire codec, settlement-statement benchmark row,
  cycle-geometry TLA+ model); working tree clean, pushed; tag `v0.1.0` (release 0.1.0,
  predates waves 26–90). Ten workspace members: `weregild`, `weregild.model`,
  `weregild.bench`, `weregild.gates`, `weregild.pdf`, `weregild.cli`, `weregild.billing`,
  `weregild.store`, `weregild.fuzz`, `examples`.
- Registry: `inv.toml` 40 invariants (WER-01..WER-40). 916 tests, 225/225 API coverage,
  259 trap sites allowlisted, z3 SMT 40 files / 269 checks unsat, 51 bench rows.

## Gate (wave 90, `tools/ci.sh` runs the same steps; last full run: 52 steps PASS with `--with-cli`)

```
blood check            -> ok
blood lint             -> 0 findings
blood test             -> 916 passed, 0 failed
blood run weregild.gates.main -- weregild                     -> G0 no-float OK (73 files)
blood run weregild.gates.main -- --inv-map <9 members>        -> OK (916 tests scanned)
blood run weregild.gates.main -- --api-coverage weregild      -> OK (225/225)
blood run weregild.gates.main -- --trap-audit                 -> OK (259 sites, 259 allowlisted)
blood run weregild.gates.main -- --doc-counts                 -> OK (quoted counts match the tree)
sh proof/smt/run.sh                                           -> files=40 checks=269 failed=0
bash tools/cli_adversarial.sh <cli-binary>                    -> 109 passed, 0 failed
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

- Toolchain 0.0.26 migration (now 0.0.29); `Money.add` signed-magnitude fast path; `payload_digest` stack
  buffer; store `esc`/`unesc` fast paths, tab-scan row parsing, consumed rows, direct buffer
  writes; PDF `clip_text`/`push_escaped_text` fast paths; shared `line_item_row`; wire path
  proven to sit at the std JSON codec floor (`bench/wire_profile.sh`).
- `bench/baseline.json` refreshed twice (51 rows); its `median_ns` columns are loaded values.
- Defects fixed: `InvoiceBook.next_number` overflow at the `u64` ceiling (now fails
  `std.Overflow`), store loaders now enforce the 64 KiB field bound, `billing.run` no longer
  mutates the caller's book on a failed run, CLI `fx` single rounding and negative-amount
  check, `pdf.page_count_for_rows`/`text_width` overflow guards, reference model and gate
  tokenizer totality. Details per wave in `CHANGELOG.md` and `docs/PERF.md`.

## Next candidates, in order of expected value

- `weregild.store` load: `bench_store_load_events_200` ~394k insts (200 events) — the per-event
  `unesc` clones are inherent to the owned API; the rest is `decimal.Decimal.parse`.
- `bench_pdf_render_invoice_128` ~155k insts — remaining cost is per-row text operators.
- `bench_wire_encode_invoice_1000` ~1.6M insts — at the std JSON codec floor (documented).
- A version bump and release note before any public push (the `v0.1.0` tag predates waves 26–52).
