# weregild — RESUME (read this first after the machine is back)

Local-only project (`~/Documents/Repos/weregild`, no GitHub push, no PRs — Louis's hold).
Toolchain: `export PATH="$HOME/.blood/bin:$PATH"` (Blood 0.0.25); z3 at `/opt/homebrew/bin/z3`.

## Where we are

- HEAD: `31d759c` (wave 27, perf pass). Remote `origin` = `https://github.com/elcoosp/weregild`
  (PRIVATE, created 2026-12-28 under Louis's repo standard; `main` pushed). Working tree clean.
- Waves 1–26 are committed locally. 10 workspace members: `weregild`, `weregild.model`,
  `weregild.bench`, `weregild.gates`, `weregild.pdf`, `weregild.cli`, `weregild.billing`,
  `weregild.store`, `weregild.fuzz`, `examples`.
- Registry: `inv.toml` 28 invariants (WER-01..WER-28). 683 tests, 163/163 API coverage,
  54 trap sites all allowlisted, z3 SMT 25 files / 188 checks unsat, 47 bench rows.

## Last measured gate (wave 26, before the pause)

```
blood check            -> ok
blood lint             -> 0 findings
blood test             -> 683 passed, 0 failed
blood run weregild.gates.main -- weregild                     -> G0 no-float OK (54 files)
blood run weregild.gates.main -- --inv-map <9 members>        -> OK (683 tests scanned)
blood run weregild.gates.main -- --api-coverage weregild      -> OK (163/163)
blood run weregild.gates.main -- --trap-audit                 -> OK (54 sites, 54 allowlisted)
sh proof/smt/run.sh                                           -> files=25 checks=188 failed=0
```

Use an isolated db dir per lane: `blood --db /tmp/wg-<lane>-db ...`.

## What wave 26 changed (perf pass, instruction-count verified)

| benchmark | insts/iter before -> after | allocs | change |
|---|---:|---|---|
| `bench_invoice_totals_1000` | 545,009 -> 326,448 (-40%) | 0 | `line_tax_from_net(item, net)` private helper; `Invoice.totals` / `LineItem.gross` stop recomputing the net |
| `bench_billing_run_50` | 452,326 -> 368,674 (-18%) | — | `billing.run` passes its totals to private `invoice_doc_with` |
| `bench_audit_verify_500` | 935,835 -> 804,328 (-14%) | 1000 -> 501 | one reusable 8-byte `Bytes` (`seq_digest_into`) across the chain walk |
| `bench_pdf_render_invoice_60` | 173,045 -> 114,958 (-34%) | 179 -> 39 | `push_escaped_text` writes escapes straight into the content-stream buffer |

Reverted as noise: a `wrap()` scale fast path in `Money.add` (-0.6% insts only).
Trap allowlist updated (`line_tax_from_net:cast|fallback` replaces `LineItem.tax:*`).

## What was in flight at the pause

- A fresh 47-row `bench/baseline.json` save (`blood bench weregild.bench --samples 8
  --warmup-ms 50 --min-ms 50 --save bench/baseline.json`) was started right before the
  pause. `--save` **appends** a second JSON object; if the file has two lines, keep the
  last line only (otherwise `--compare` fails with Extra data), then run
  `blood bench weregild.bench --samples 8 --warmup-ms 50 --min-ms 50 --compare bench/baseline.json`
  (expect exit 0; `wall_suspect` rows clear after 3 passes; the machine is shared and
  loaded, so a retry is normal).
- If the baseline save did not finish, `bench/baseline.json` is still the valid wave-22
  47-row baseline; just re-run the save above.

## Exactly what to do next (when the machine is back)

1. `cd ~/Documents/Repos/weregild && git status --short` — expect clean. Confirm `blood
   --version` is 0.0.25.
2. Normalise `bench/baseline.json` if it has two JSON objects (keep the newest line),
   commit if it changed, then run the compare above.
3. Re-run the gate block from "Last measured gate" above to confirm nothing drifted.
4. Perf improvements continue from here — the next candidates, in order of expected value:
   - `weregild.pdf/layout.blood`: `clip_text` allocates a new `str` per row field; a
     `clip_text_into(out, ...)` or width-bounded slice would cut the remaining 39 allocs.
   - `weregild.wire.encode_invoice` / `decode_invoice` (1.8M / 1.2M insts per 1000 lines):
     string building via `decimal.Decimal.to_str` and JSON struct cloning.
   - `AuditLog.append`: still allocates `std.bytes.of_str(payload)` per append; short
     payloads (<128 bytes) could be copied to a stack buffer (needs a trap-allowlist entry).
   - Measure with `insts` (`--save` a temp JSON and read the `insts` field), not wall
     time: the shared Mac mini is at load 70–90 and wall medians swing 2–3x.
5. Competitor context (docs/COMPETITORS.md): blood-money is ~1.5x faster on dependent
   `Money.add` chains; weregild is 55–70x faster on multiply+round. Its source copy and
   bench copy live under `~/.capy/work/wg-competitors/` (never inside this repo).

## Useful commands

```sh
export PATH="$HOME/.blood/bin:$PATH"
cd ~/Documents/Repos/weregild
blood --db /tmp/wg-w27-db check && blood --db /tmp/wg-w27-db lint && blood --db /tmp/wg-w27-db test
blood --db /tmp/wg-w27-db run weregild.gates.main -- weregild
blood --db /tmp/wg-w27-db run weregild.gates.main -- --inv-map weregild weregild.model \
  weregild.pdf weregild.cli weregild.billing weregild.store weregild.fuzz weregild.bench weregild.gates
blood --db /tmp/wg-w27-db run weregild.gates.main -- --api-coverage weregild
blood --db /tmp/wg-w27-db run weregild.gates.main -- --trap-audit
sh proof/smt/run.sh
```

Captain artifacts: `~/.capy/artifacts/captain-bloody/reports/jam_01MAWVP37ZC7R50F0CNHT19RGP.md`
(waves 1–25; wave 26 is in CHANGELOG.md and docs/PERF.md).
