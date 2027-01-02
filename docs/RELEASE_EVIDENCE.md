# weregild — release evidence (0.1.1)

Recorded 2027-01-01 on Blood 0.0.29 (macOS arm64) at the release commit
`47ba53cb5f2441ece7bc2ea577511c1da6e11c5b` (tag `v0.1.1`). Every command was run from the
repository root with `export PATH="$HOME/.blood/bin:$PATH"` and an isolated store.

Earlier snapshots of this file (waves 12–41, Blood 0.0.25/0.0.26) are kept in the git
history; the numbers below are the ones the 0.1.1 tag carries.

## Release-gate run at the tag (2027-01-01, 53 steps)

```sh
bash tools/ci.sh --with-cli --db /tmp/wg-ci-011-db
```

Final result: **exit 0**, `PASS: weregild release gate (53 steps)`. Measured output:

| Step | Measured output | Exit |
|---|---|---:|
| `blood check` | `ok: check` | 0 |
| `blood lint` | `ok: 0 lint findings` | 0 |
| `blood test` | `ok listed=0 picked=922 executed=922 passed=922 failed=0 skipped=0 refused=0` | 0 |
| G0 no-float gate | `G0 no-float: OK (73 files scanned)` | 0 |
| INV-id gate | `INV-id gate: OK (922 tests scanned)` | 0 |
| API-coverage gate | `API coverage gate: OK (226/226 public functions mapped, 226 entries, 0 uncovered, 0 stale)` | 0 |
| trap-audit gate | `trap audit gate: OK (265 sites, 265 allowlisted, 0 unreviewed, 0 stale)` | 0 |
| doc-counts gate | `doc counts gate: OK (tests 922, invariants 40, T3 32, proven 32, hashed 30, API 226, traps 265, SMT 40/269, bench rows 51, fuzz targets 9, toolchain 0.0.29)` | 0 |
| SMT proofs | `files=40 checks=269 failed=0` (all `unsat`, Z3 5.5.0) | 0 |
| TLA+ models | 41 gates, every one ending `tla gate: OK (N configs, model ...)` | 0 |
| CLI build | `ok: built weregild.cli.main -> .../weregild` | 0 |
| CLI version smoke | `weregild 0.1.1` | 0 |
| CLI adversarial table | `cli adversarial: 156 passed, 0 failed` | 0 |

The benchmark compare step is skipped in that run (`--with-bench` not passed): the host
had sat at load 30–40 all day, so no absolute timing from this window is publishable.
Benchmarks are recorded as interleaved ABBA ratios in `docs/PERF.md` against
`bench/baseline.json` (51 rows).

## What makes up the evidence

- **Tests**: 922 `blood test` declarations across the workspace (the gates scan 9 roots;
  `examples` carries none), every one citing a registered invariant id
  (`proof/INV_MAP.md`, 0 missing).
- **Invariants**: 40 in `inv.toml` (T0 6, T2 1, T3 32, T4 1); 32 z3-proven, 30 carrying
  a recorded `sha256` artifact hash (the doc-counts gate counts the 30 declarations; the
  hashes themselves were recomputed by hand and match the files under `proof/`).
- **SMT**: 40 `.smt2` files, 269 checks, all `unsat` (`sh proof/smt/run.sh`).
- **TLA+**: 41 models with their mutant configs (`tools/tla_*.sh`, every script a
  `run_step` in `tools/ci.sh`).
- **Fuzz**: 9 `weregild.fuzz` targets; the saved two-seed soak in
  `proof/coag_campaign.json` records 294,912 executions with 0 failures.
- **External oracle**: the Python-decimal fixture holds 52,116 entries with 0 failures
  (`fixtures/goldens.json`, `docs/ORACLE.md`).
- **Blind review**: every wave landed through a fresh non-author reviewer; the last wave
  before the tag (wave 102, the PDF VAT breakdown) returned ship after one High defect was
  fixed, and the release-head gate was re-run on the tagged commit itself.

## Caveats

- aorte usage/parse failures return exit code `2` in the measured binary (`no argument`,
  unknown subcommand/flag, missing flag value); `docs/API.md`, `docs/ERRORS.md` and
  `docs/LIMITS.md` agree on `2`, and `tools/cli_adversarial.sh` pins it.
- An unwritable `--out` path exits `1` with no diagnostic line (the CLI maps
  `std.sys.IoError` to status `1` and prints nothing); the script asserts the exit code
  and the absence of crash/trap output.
- GitHub Actions ran again on 2027-01-01 after the account billing block lifted: run
  `53135326596` (main at `465f4d5`) took the `SMT proofs` job to success and failed the
  release-gate job at step 51 on a stale benchmark checksum
  (`CHECKSUM_MISMATCH weregild.bench.bench_billing_run baseline expected=1384 got=1458`,
  the PDF VAT breakdown rows wave 102 added). `bench/baseline.json` was refreshed from the
  wave-104 tree (`docs/PERF.md` §"Wave 104") and the next run `53141318692` on that fix
  (`328dcf1`) is green in both jobs (release gate 53 steps, SMT campaign). The local
  53-step gate remains the record of truth: it, not the hosted run, is what the numbers
  above are measured from.
- `docs/LIMITS.md` lists what weregild does not claim — the ones a release reader should
  know first are repeated in the README and in the `v0.1.1` release notes.
