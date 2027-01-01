# weregild — release guide

This document describes how weregild is versioned, gated, proven ready, published,
rolled back, and how its dependencies are pinned. It is the companion to
[RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md) and [CHANGELOG.md](../CHANGELOG.md).

## Versioning

- weregild follows **Semantic Versioning 2.0.0** (`MAJOR.MINOR.PATCH`).
- The current release is **0.1.0**. It is the first public version of the delivered
  surface (R0–R6, W2–W14). The version string lives in one place:
  `weregild/weregild.blood` (`pub const weregild.VERSION: str = "0.1.0"`), and the CLI
  reports it through `weregild version`.
- **The `v0.1.0` tag is behind `main`.** It was cut on 2026-12-28 at `6b95318` (28
  invariants and 683 tests, with no `.tla` model in the tree); `main` is 247 commits
  ahead. Shipping the current tree is a new tag — bump `VERSION`, add the top
  `CHANGELOG.md` entry, tag `v0.1.1` — never a moved `v0.1.0`.
- `0.x` rules: a `0.MINOR.0` bump may include breaking API changes; a `0.0.PATCH` bump
  is backward compatible. From `1.0.0` onward, SemVer applies without the `0.x` carve-out.
- A release is three synchronized facts: the `VERSION` constant, the top entry in
  `CHANGELOG.md`, and the annotated local git tag `v0.1.0`.
- The invariant registry `inv.toml` has its own `version = 1` schema version; tier
  changes are ratchet-only and never lower while a release is in flight.

## Release gate command list

The one command that runs everything (50 steps: check, lint, tests, G0, INV-id, API
coverage, trap audit, doc counts, SMT, the thirty-eight TLA+ models, CLI build + the
109-case adversarial table):

```sh
export PATH="$HOME/.blood/bin:$PATH" BLOOD_TOOLCHAIN=0.0.29
bash tools/ci.sh --with-cli --db /tmp/wg-release-db   # expect: PASS: weregild release gate (50 steps)
```

The individual commands, if you need to run one of them alone — from the repository
root with Blood `0.0.29` on `PATH`:

```sh
export PATH="$HOME/.blood/bin:$PATH"
DB=/tmp/wg-release-db

# 1. Whole-workspace typecheck (10 members)
blood --db "$DB" check

# 2. Lint (expect: ok: 0 lint findings)
blood --db "$DB" lint

# 3. Full deterministic test suite (expect: 913 passed, 0 failed)
blood --db "$DB" test

# 4. G0 no-float gate over the library source
blood --db "$DB" run weregild.gates.main -- weregild

# 5. INV-id gate: every test cites an INV-id, every id exists in inv.toml
blood --db "$DB" run weregild.gates.main -- --inv-map \
  weregild weregild.model weregild.pdf weregild.cli weregild.billing \
  weregild.store weregild.fuzz weregild.bench weregild.gates

# 6. Trap-site gate: every trap site is allowlisted (expect: 249 sites, 249 allowlisted)
blood --db "$DB" run weregild.gates.main -- --trap-audit

# 6b. Doc-count gate: quoted counts in README/CLAIMS/STATUS vs the tree
blood --db "$DB" run weregild.gates.main -- --doc-counts

# 7. API-coverage gate: every public function is mapped to an INV-id (224/224)
blood --db "$DB" run weregild.gates.main -- --api-coverage weregild

# 8. Machine-checked SMT proofs (expect: files=40 checks=269 failed=0)
sh proof/smt/run.sh
#    38 TLA+ models, each its own script and its own `run_step` in tools/ci.sh:
for t in tools/tla_*.sh; do bash "$t" || { echo "TLA gate failed: $t"; break; }; done

# 9. Benchmark baseline save + compare (same flags on both runs)
blood --db "$DB" bench weregild.bench \
  --samples 8 --warmup-ms 50 --min-ms 50 --save bench/baseline.json
blood --db "$DB" bench weregild.bench \
  --samples 8 --warmup-ms 50 --min-ms 50 --compare bench/baseline.json

# 10. CLI build + smoke run
blood --db "$DB" build weregild.cli.main -o /tmp/weregild
/tmp/weregild version
/tmp/weregild tax 100.00 FR standard
/tmp/weregild fx 100.00 EUR USD
/tmp/weregild invoice --out /tmp/weregild-invoice.pdf

# 11. Coag fuzz campaign edge (fresh work directory; 9 targets)
blood --db "$DB" check weregild.fuzz
blood --db "$DB" build weregild.fuzz.main -o /tmp/wg-fuzz
rm -rf /tmp/wg-fuzz-work /tmp/wg-fuzz-evidence.json
/tmp/wg-fuzz 20261228 4096 2 /tmp/wg-fuzz-work /tmp/wg-fuzz-evidence.json
```

Historical evidence (WAVE 14 snapshot, 645 tests; kept as a record — current counts are in `docs/STATUS.md`): 9 members checked, 535
tests passed, G0 `OK` over the library tree (45 files scanned), INV-id gate `0 missing`,
trap-audit gate `54 sites, 54 allowlisted, 0 unreviewed, 0 stale`, API coverage `162/162
mapped, 0 uncovered, 0 stale`, SMT `files=24 checks=178 failed=0` over
`proof/smt/*.smt2`, benchmark checksums matching with every `slo.toml` budget met, CLI
smoke commands exit 0 (aorte usage failures exit 2), and the coag campaign reports
`failures: 0` across eight targets (32,768 executions at 4,096 per target in
`proof/coag_campaign.json`). The external Python-decimal oracle fixture holds 52,116
entries with 0 failures (`docs/ORACLE.md`, `proof/oracle_diff.json`).

## Proof-first readiness criteria

A release is ready only when all of the following hold:

1. **Registry is complete and honest.** `inv.toml` has 40 invariants, each with a
   current tier, a target tier, and a status. Snapshot: T0 6 (`WER-03/09/10/18/20/25`),
   T2 1 (`WER-17`), T3 32, T4 1 (`WER-21`). No tier is above its declared target.
2. **No open trap caveats.** `docs/TRAP_AUDIT.md` reports 186 classified sites, 0 open
   caveats, 0 `assert` sites and 0 native `/` sites in library source (`WER-17`); the
   automated trap-site gate reports 249 sites, 249 allowlisted, 0 unreviewed, 0 stale.
3. **Artifact hashes are current.** Every `artifact_hash` in `inv.toml` must match the
   bytes of its `proof/` artifact. Verified for 30/30 hashed artifacts at this snapshot:
   `sha256sum proof/...` matches `inv.toml`.
4. **No T4 without justification.** The single registry T4 entry (`WER-21`, locale
   formatting through glotte) carries a `justification` naming the external CLDR-derived
   dataset and the exact fallback path. The external Python-decimal oracle fixture
   (`fixtures/goldens.json`, `docs/ORACLE.md`, 52,116 entries) is supplementary T4 residue
   for WER-06/07/12/14 and does not change a registry tier. A new T4 entry without a
   justification blocks release.
5. **Gates are green and not lowered.** G0–G8, G-INV, the trap-audit gate and the
   API-coverage gate pass; budgets in `slo.toml` are unchanged or raised by evidence,
   never lowered to pass.
6. **Reference model still validates the kernels.** The `weregild.model` differential
   artifacts and `proof/TIER_AUDIT.md` honesty flags are present and current.
7. **Docs are in sync.** `SPEC.md`, `docs/API.md`, `docs/ERRORS.md`, `docs/SECURITY.md`,
   `docs/STATUS.md`, `docs/ORACLE.md`, `docs/RELEASE_EVIDENCE.md`,
   `proof/INV_MAP.md`, `proof/API_COVERAGE.md` describe the tree being released.

## Publish steps

State: the repository `elcoosp/weregild` exists and is **private**, `main` and the tag
`v0.1.0` are pushed, and there is no GitHub release object. Visibility is a held
decision.

1. Run the full gate above and confirm `PASS: weregild release gate (50 steps)`.
2. Confirm the checklist in [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md) is complete.
3. For a release of the current tree, bump the version and tag it (a new tag, because
   `v0.1.0` is 247 commits behind and published history is never rewritten):

   ```sh
   # weregild/weregild.blood: pub const weregild.VERSION: str = "0.1.1"
   # CHANGELOG.md: new top section for 0.1.1
   git commit -am "Release 0.1.1: changelog dated, version bumped"
   git tag -a v0.1.1 -m "weregild 0.1.1"
   git push origin main v0.1.1
   gh release create v0.1.1 --title "weregild 0.1.1" --notes-file CHANGELOG.md
   ```

4. Make the repository public only when that decision is taken:

   ```sh
   gh repo edit elcoosp/weregild --visibility public --accept-visibility-change-consequences
   ```

## Rollback

- **Before publish (unpushed work):** re-cut the new version's tag on the corrected
  commit and re-run the gate; nothing has been consumed yet. Published tags are never
  moved.
- **After publish:** never rewrite published history. Revert the faulty commit on `main`
  with `git revert <sha>`, ship a `0.1.2` patch release with a fresh tag, and mark the
  affected `gh release` as a pre-release or edit its notes to point at the fix. If a
  dependency pin was the cause, restore the prior tag in `package.blood`, re-run
  `blood pkg lock`, and release the corrected lockfile in the patch.
- **Store/data compatibility:** `weregild.store` documents are versioned by the
  `WEREGILD-STORE<TAB>1` header. A rollback must not change the on-disk format in place;
  introduce a new header version and a migration instead.

## Dependency pin policy

All dependencies are pinned by tag in the manifests and locked by exact commit plus
BLAKE3 hash in `package.lock`; `blood pkg lock` is rerun on any pin change.
Never consume another project of this org by cloning it into the tree; use a `Dep`.

| Dependency | Source | Pin | Notes |
|---|---|---|---|
| `decimal` | Blood 0.0.29 std (`pkg/decimal`) | `.Blood` 0.0.29 | exact base-10 arithmetic; no binary float |
| `merkle` | Blood 0.0.29 std (`pkg/merkle`) | `.Blood` 0.0.29 | SHA-256 leaf/node hashing for the audit chain |
| `pdf` | Blood 0.0.29 std (`pkg/pdf`) | `.Blood` 0.0.29 | PDF validator used by tests/edge only |
| `glotte` | `https://github.com/elcoosp/glotte.git` | tag `v0.9.1` | locale money formatting data |
| `aorte` | `https://github.com/elcoosp/aorte.git` | tag `v0.1.2` | CLI argument parsing edge |
| `coag` (`coag.campaign`, `coag.corpus`, `coag.cov`, `coag.fit`, `coag.report`) | `https://github.com/elcoosp/coag.git` | tag `v0.2.5` | fuzz campaign edge |
| `config`, `toml`, `verify` | Blood 0.0.29 std | `.Blood` 0.0.29 | transitive dependencies of the edge tools |

- Pin new dependencies by annotated tag or full commit SHA, then regenerate
  `package.lock`; never float a branch.
- Library package `weregild` declares `caps: []` and no `needs`; capabilities stay on
  the edges (`weregild.cli`, `weregild.store`, `weregild.gates`, `weregild.fuzz`).
- Dependency assumptions are tracked in `PROOF_HOLES.md` (H-01, H-02, H-04, H-05).
- The external oracle generator `tools/gen_goldens.py` uses only the Python 3 standard
  library (`decimal`, `fractions`, `json`); it is a development/release tool, not a
  runtime or build dependency. `python3 tools/gen_goldens.py` regenerates
  `fixtures/goldens.json` byte-for-byte.
