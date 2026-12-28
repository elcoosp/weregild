# weregild — release readiness checklist

Release: **0.1.0** (2026-12-28). Toolchain: Blood `0.0.25`. This checklist is verified
against the repository tree at the U3 snapshot; every ticked line names the file or
command that proves it. Unticked items are not present in the tree and are not claimed.

## Licensing and top-level files

- [x] `LICENSE-MIT` present (`MIT` license text) — repository root.
- [x] `LICENSE-APACHE` present (`Apache License 2.0` text) — repository root.
- [x] Dual license declared as `MIT OR Apache-2.0` in `AGENTS.md`, `ARCHITECTURE.md`, `README.md`.
- [x] `README.md` present (module map, build and gate commands).
- [x] `CHANGELOG.md` present (Keep-a-Changelog, 0.1.0 entry).
- [x] `AGENTS.md`, `ARCHITECTURE.md`, `SPEC.md`, `CLAIMS.md`, `PROOF_HOLES.md` present.
- [x] `inv.toml` present (27 invariants), `slo.toml` present, `package.lock` present,
      `workspace.blood` present (9 members).

## Required documentation

- [x] `docs/API.md` — public API reference (148 public functions).
- [x] `docs/SECURITY.md` — threat model and security review.
- [x] `docs/ERRORS.md` — typed error model.
- [x] `docs/GOLDENS.md` — golden expectations catalogue.
- [x] `docs/PERF.md` — performance baseline and SLO budgets.
- [x] `docs/FUZZING.md` — tape suite and coag campaign.
- [x] `docs/SMT_PROOFS.md` — Z3 SMT-LIB2 machine-checked proofs.
- [x] `docs/TRAP_AUDIT.md` — totality/trap audit (83 sites, 0 open).
- [x] `docs/STORE.md` — durable store format and limitations.
- [x] `docs/STATUS.md`, `docs/LEMMAS.md`, `docs/FORMATS.md`, `docs/CONTRACTS.md`.
- [x] `docs/RELEASE.md` — versioning, gate list, readiness criteria, publish, rollback, pins.
- [x] `docs/RELEASE_CHECKLIST.md` — this file.
- [ ] `docs/RELEASE_EVIDENCE.md` — **not present in the tree at this snapshot**; owned by
      the WAVE 12 release-evidence lane. Do not tick until it lands and is verified.
- [x] Phase ledgers `docs/R0.md`, `docs/phases/R1.md` … `docs/phases/R6.md` present.

## Proof-first readiness

- [x] `inv.toml` has 27 invariants: T0 6 (`WER-03/09/10/18/20/25`), T2 1 (`WER-17`),
      T3 19, T4 1 (`WER-21`); all statuses present.
- [x] The single T4 entry `WER-21` carries a `justification` (glotte CLDR dataset, exact
      fallback path).
- [x] Artifact hashes current: all 19 hashed artifacts in `inv.toml` match the SHA-256 of
      their `proof/` file (verified by recomputation).
- [x] `docs/TRAP_AUDIT.md` summary: 83 sites, 83 classified, 0 open caveats, 0 `assert`,
      0 native `/` in library source.
- [x] `proof/TIER_AUDIT.md` and `proof/API_COVERAGE.md` present.
- [x] `proof/INV_MAP.md` present (496 tests mapped).
- [x] `proof/z3_proofs.json` and `proof/smt/run.sh` present; 26 SMT-LIB2 files in
      `proof/smt/`.
- [x] `proof/coag_campaign.json` present (6 targets, 12,288 executions, 0 failures).

## Gate status (snapshot in `docs/STATUS.md`)

- [x] `check` — 9 workspace members ok.
- [x] `lint` — 0 findings.
- [x] `test` — 496 tests passed, 0 failed (source count matches: 496 `test` declarations).
- [x] G0 no-float gate — `blood run weregild.gates.main -- weregild` green.
- [x] INV-id gate (`--inv-map` over all 9 members) — 0 missing.
- [x] API-coverage gate (`--api-coverage weregild`) — 148/148 mapped, 0 uncovered,
      0 stale.
- [x] SMT proofs — `sh proof/smt/run.sh`, 0 failures, all obligations `unsat`.
- [x] Bench baseline `bench/baseline.json` and ledger `bench/ledger.jsonl` present.
- [x] CLI build + smoke commands documented in `README.md` and `docs/RELEASE.md`.
- [x] Coag campaign command and evidence documented in `docs/FUZZING.md`.

## Publish hold

- [x] No GitHub repository, release, or tag has been created for this wave (local-only
      preparation; publish hold respected).
- [ ] Publish step (`gh repo create elcoosp/weregild`, push `main` and tag `v0.1.0`) —
      **blocked by hold**; run only after the hold lifts as described in `docs/RELEASE.md`.
