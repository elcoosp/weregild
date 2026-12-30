# weregild — release evidence (WAVE 12 lane U2; refreshed WAVE 14 lane W3)

Recorded 2026-12-28 on Blood 0.0.25 (macOS arm64). Every command was run from the
repository root with `export PATH="$HOME/.blood/bin:$PATH"` and the isolated store
`--db /tmp/wg-U2-db`. No binary float or regex appears in the added source.

## Wave 19 dry run (2026-12-28, Blood 0.0.25, macOS arm64)

Full release-gate dry run, lane B3, isolated store `/tmp/wg-B3-db`:

```sh
bash tools/ci.sh --db /tmp/wg-B3-db --with-bench --with-cli
```

Final result: **exit 0**, `PASS: weregild release gate (12 steps)`, bench compare ran,
CLI adversarial ran. Measured output:

| Step | Measured output | Exit |
|---|---|---:|
| `blood check` | `ok: check` | 0 |
| `blood lint` | `ok: 0 lint findings` | 0 |
| `blood test` | `ok listed=0 picked=652 executed=119 passed=652 failed=0 skipped=0 refused=0 cached=533` | 0 |
| G0 no-float gate | `G0 no-float: OK (51 files scanned)` | 0 |
| INV-id gate | `INV-id gate: OK (678 tests scanned)` | 0 |
| API-coverage gate | `API coverage gate: OK (162/162 public functions mapped, 158 entries, 0 uncovered, 0 stale)` | 0 |
| trap-audit gate | `trap audit gate: OK (54 sites, 54 allowlisted, 0 unreviewed, 0 stale)` | 0 |
| SMT proofs | `files=24 checks=178 failed=0` (all `unsat`, Z3 5.5.0) | 0 |
| benchmark compare | `bench: 40 benchmarks (-O3)`, 0 `CHECKSUM_MISMATCH`, 0 `BENCH_REGRESSION` | 0 |
| CLI build | `ok: built weregild.cli.main -> ...` | 0 |
| CLI version smoke | `weregild 0.1.0` | 0 |
| CLI adversarial table | `cli adversarial: 33 passed, 0 failed` | 0 |

Benchmark note: the first dry-run attempt aborted at step 9 on the committed W18
`bench/baseline.json`: `CHECKSUM_MISMATCH weregild.bench.bench_store_load_book baseline
expected=0 got=3` (the bench returns `applied_count()` for its 3-entry journal) and three
`BENCH_REGRESSION` alerts on the store save benchmarks (`bench_store_save_book` +3.03%
insts, heap 8,920 -> 9,952 B; `bench_store_save_events_200` +9.03% insts, heap 63,674 ->
81,378 B; `bench_store_save_invoice` +5.77% insts, heap 12,696 -> 14,752 B). The W18
baseline predated the W18 store-save-bounds changes and was stale relative to the
committed source. The baseline was refreshed with the documented command
(`blood --db /tmp/wg-B3-db bench weregild.bench --samples 8 --warmup-ms 50 --min-ms 50
--save bench/baseline.json`, 40 rows), after which `--compare bench/baseline.json` exited
0 on three consecutive runs with no `CHECKSUM_MISMATCH` and no `BENCH_REGRESSION`. The W19
run is appended to `bench/ledger.jsonl` (line 8). The full `tools/ci.sh` run above was then
repeated and exited 0.

No step of `tools/ci.sh` needed a script change.

## WAVE 14 snapshot (2026-12-28, Blood 0.0.25, macOS arm64)

Docs consistency sweep over the current tree: 535 `test` declarations, 9 workspace
members, 27 invariants (T0 6, T2 1, T3 19, T4 1) with 19/19 artifact hashes current.
Measured from the repository root with `export PATH="$HOME/.blood/bin:$PATH"` and the
isolated store `--db /tmp/wg-W3-db`:

| Command | Measured output | Exit |
|---|---|---:|
| `blood --db /tmp/wg-W3-db run weregild.gates.main -- weregild` | `G0 no-float: OK (45 files scanned)` | 0 |
| `blood --db /tmp/wg-W3-db run weregild.gates.main -- --inv-map weregild weregild.model weregild.pdf weregild.cli weregild.billing weregild.store weregild.fuzz weregild.bench weregild.gates` | `INV-id gate: OK (645 tests scanned)` | 0 |
| `blood --db /tmp/wg-W3-db run weregild.gates.main -- --trap-audit` | `trap audit gate: OK (54 sites, 54 allowlisted, 0 unreviewed, 0 stale)` | 0 |
| `blood --db /tmp/wg-W3-db run weregild.gates.main -- --api-coverage weregild` | `API coverage gate: OK (162/162 public functions mapped, 148 entries, 0 uncovered, 0 stale)` | 0 |
| `sh proof/smt/run.sh` | `files=24 checks=178 failed=0`, every obligation `unsat` | 0 |
| `blood --db /tmp/wg-W3-db test weregild/oracle_tests.blood` | `ok listed=0 picked=11 executed=11 passed=11 failed=0 skipped=0 refused=0` | 0 |

Evidence artifacts checked in the tree:

- `proof/coag_campaign.json`: 8 targets (`wer-08-parse`, `wer-06-add-sub`,
  `wer-07-allocate`, `wer-11-tax`, `wer-15-wire`, `wer-01-invoice-totals`,
  `wer-15-money-wire`, `wer-16-pdf`), 4,096 executions per target (32,768 total), 0
  failures.
- `fixtures/goldens.json` / `proof/oracle_diff.json`: 52,116 external Python-decimal
  oracle entries (tax_on 18,018; tax_from_gross 18,018; prorate 8,085; allocate 198; fx
  231), 0 failures.
- `proof/INV_MAP.md`: `Tests scanned: 549; missing INV-id: 0`.
- `proof/smt/`: 24 `.smt2` files, 178 `(check-sat)` checks.

During this lane's full-suite run another lane was concurrently editing
`weregild/oracle_tests.blood`, `fixtures/goldens.json` and `weregild.bench`; the full
`blood test` reported one transient failure in `oracle fixture header matches declared
counts`, and the same oracle file re-run alone passed 11/11. The 535-test green snapshot
is the tree recorded in the wave 13 commit (`6e05c33`).

## WAVE 12 commands and measured outputs

| Command | Measured output | Exit |
|---|---|---:|
| `blood --db /tmp/wg-U2-db build weregild.cli.main -o /tmp/wg-cli-adversarial` | `ok: built weregild.cli.main -> /tmp/wg-cli-adversarial` | 0 |
| `tools/cli_adversarial.sh` | `cli adversarial: 33 passed, 0 failed` | 0 |
| `blood --db /tmp/wg-U2-db test weregild -k "invoice membership"` | `ok listed=0 picked=6 executed=6 passed=6 failed=0 skipped=0 refused=0` | 0 |
| `blood --db /tmp/wg-U2-db test weregild.pdf -k "pdf membership"` | `ok listed=0 picked=5 executed=5 passed=5 failed=0 skipped=0 refused=0` | 0 |
| `blood --db /tmp/wg-U2-db check` | `ok: check` | 0 |
| `blood --db /tmp/wg-U2-db lint` | `ok: 0 lint findings` | 0 |
| `blood --db /tmp/wg-U2-db test weregild weregild.pdf` | `ok listed=0 picked=385 executed=379 passed=385 failed=0 skipped=0 refused=0 cached=6` | 0 |
| `blood --db /tmp/wg-U2-db test` (full workspace) | `ok listed=0 picked=517 executed=169 passed=517 failed=0 skipped=0 refused=0 cached=348` | 0 |

## CLI adversarial table

`tools/cli_adversarial.sh` builds `weregild.cli.main` to `/tmp/wg-cli-adversarial` unless a
binary path is supplied as `$1`. It runs 33 invocations, prints `PASS`/`FAIL` per case,
checks that no crash/trap token (`panic`, `SIGSEGV`, `EnsuresViolation`, `trap`,
`unreachable`, …) appears in stdout/stderr, and validates the written PDF headers and
trailers. Result: `33 passed, 0 failed`, exit `0`.

Covered cases and asserted exit codes:

- Usage errors (exit 2): no arguments, unknown subcommand (`nope`), unknown global flag
  (`--nope`), unknown subcommand flag (`version --bogus`), missing positionals (`tax`),
  missing flag values (`invoice --out`, `invoice --number`).
- `tax` input errors (exit 1): invalid net `abc`, `1.234`, empty string, negative `-1`
  passed after `--`, 30-digit overflow, unknown country `ZZ`, unknown category `weird`,
  JPY-scale fraction `100.123`, JPY country code `1000 JPY`, unicode net `１２.３４`,
  unicode country `FRÉ`.
- `fx` cases: unknown source/target currency (exit 1), zero amount (exit 0, `USD 0.00`),
  negative amount (exit 1), same currency (exit 0, `EUR 10.00`), invalid amount (exit 1).
- `invoice` cases: `--out` into a missing/unwritable directory (exit 1), `--out` pointing
  at a directory (exit 1), special characters in `--number` (exit 0, valid `%PDF-1.7` …
  `%%EOF`), unicode in `--number` (exit 0, valid PDF).
- Positive controls: `version` (exit 0, `weregild 0.1.0`), `tax 100.00 FR standard`
  (exit 0, `rate=20.00% tax=EUR 20.00 gross=EUR 120.00`), `fx 100.00 EUR USD`
  (exit 0, `fx: 100.00 EUR -> USD 108.23`).

## PDF membership tests

`weregild.pdf/pdf_membership_tests.blood` renders `InvoiceDoc` tables with N lines for
N in {1, 5, 33, 65} (expected pages 1, 1, 2, 3). Per case it asserts:

- every line description and amount string occurs exactly once in the extracted page set;
- page count equals `summary.pages == collect_pages.len() == page_count_for_rows(N)`;
- `Subtotal:`, `Tax:` and `Total:` appear on the final page only;
- `Page N of M` appears on every page;
- each line lands on its expected `ROWS_PER_PAGE` page;
- a 33-line invoice built from the production `weregild.invoice` API prints exactly 33
  description rows and 66 numeric cells.

Invariants cited: WER-16 (plus WER-01/WER-19 for the production-invoice row-count test).

## Invoice membership tests

`weregild/invoice_membership_tests.blood` covers N in {1, 5, 33, 65} with all-duplicate
product lines and a mixed 5-product cycle (including duplicate products). It recomputes
each line's net, tax and gross independently with `Money.mul` and `Money.add`, then
asserts:

- `Invoice.line_count() == N`;
- `totals.subtotal == sum(line net)` and `totals.tax == sum(line tax)`;
- `totals.total == sum(line gross)` and `totals.total == subtotal + tax`;
- duplicate products are counted per line: `subtotal == scale_by(one_net, N)` and
  `total == scale_by(one_gross, N)`;
- exact formatted totals for each N and for the mixed product set.

Invariants cited: WER-01, WER-19.

## CLI fixes made in this lane

`weregild.cli/main.blood` previously accepted negative amounts in `tax` and `fx`; both
paths now print a `must not be negative` diagnostic and exit `1`. Zero amounts and
same-currency FX conversions remain valid (exit 0). PDF row-count evidence for the
production invoice lives in `weregild.pdf/pdf_membership_tests.blood` because the
`weregild` package cannot depend on `weregild.pdf` without a dependency cycle.

## Caveats

- aorte usage/parse failures return exit code `2` in the measured binary (`no argument`,
  unknown subcommand/flag, missing flag value); `docs/API.md` prose says aorte parse
  failures exit `1`. The adversarial script pins the measured behavior (`2`).
- An unwritable `--out` path exits `1` with no diagnostic line (the CLI maps `std.sys.IoError`
  to status `1` and prints nothing); the script asserts the exit code and absence of
  crash/trap output.

## Release-gate run, wave 41 (2026-12-30)

`bash tools/ci.sh --with-cli --db /tmp/wg-w41-ci-db` on `478f854` (Blood 0.0.26, macOS arm64):

- 11 steps, `PASS: weregild release gate`.
- `blood check` ok, `blood lint` 0 findings, `blood test` 687/687.
- G0 no-float 54 files, INV-id 687 scanned / 0 missing, API coverage 163/163, trap audit
  56 sites / 56 allowlisted.
- SMT: 25 files, 188 checks, all unsat.
- CLI build ok, `weregild 0.1.0` version smoke, CLI adversarial table 33 passed / 0 failed.
- `--with-bench` was skipped for this run (host load ~25-50); benchmark comparisons are the
  per-wave ABBA pairs recorded in `docs/PERF.md`.
