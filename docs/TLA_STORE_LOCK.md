# TLA+ model — store single-writer lock

`WER-39` covers single-writer mutual exclusion for the durable store:
`acquire_lock(path)` creates the sibling lock file `<path>.lock` with an exclusive create
(`O_CREAT|O_EXCL` on POSIX) and fails `std.Malformed` when the lock already exists,
`release_lock(path)` removes it and is idempotent when absent, and `lock_is_held(path)`
reports whether the lock file exists. This model gives the lock — a finite holder set, the
lock existence bit and the reported state — an explicit transition-system check.

`specs/weregild_store_lock.tla` models `weregild.store/store.blood`'s `acquire_lock`,
`release_lock` and `lock_is_held`:

- `Acquire(h)` succeeds only when the lock is absent (unless the second-acquire mutant is
  on): the lock file appears, the holder set becomes `{h}`, the report turns true and the
  status is `acquired`. When the lock already exists it fails `std.Malformed` and leaves
  the lock existence bit, holder set, report and oracle unchanged;
- `Release` removes the lock, clears the holder set and reports false; releasing an
  already-absent lock is a stutter (idempotent);
- `report` is the `lock_is_held` observation, which must equal lock existence.

The finite abstraction uses two holder identities `{"h1", "h2"}`, the lock existence bit,
a holder set, the reported boolean, a last-status token, and an independent holder-count
oracle in `[Holders -> 0..2]` maintained from successful acquires and clears (the
holder-set oracle is `{h : oracleCount[h] > 0}`, derived from the counts rather than copied
from the implementation's `holders`).

| File | Role |
| --- | --- |
| `specs/weregild_store_lock.tla` | model: lock existence, holder set, report, oracle and the WER-39 invariants |
| `specs/weregild_store_lock.cfg` | main config: exclusive acquire, idempotent release and accurate reporting |
| `specs/weregild_store_lock-mutant-two-holders.cfg` | mutant: acquire records two holders on one lock — must fail |
| `specs/weregild_store_lock-mutant-second-acquire.cfg` | mutant: a second acquire succeeds instead of failing — must fail |
| `specs/weregild_store_lock-mutant-release-while-held.cfg` | mutant: release removes the lock but keeps the holder — must fail |
| `specs/weregild_store_lock-mutant-release-not-idempotent.cfg` | mutant: releasing an absent lock recreates the lock — must fail |
| `specs/weregild_store_lock-mutant-report-false.cfg` | mutant: `lock_is_held` reports false while held — must fail |
| `specs/weregild_store_lock-mutant-oracle-non-identity.cfg` | mutant: the oracle ignores successful acquires (non-identity) — must fail |
| `tools/tla_store_lock.sh` | gate: runs all seven configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-39 mechanism note |
| `proof/tla_store_lock.json` | gate record |

## Run

```sh
./tools/tla_store_lock.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both guards, requires TLC exit 12 on each
invariant violation, and requires `docs/TLA_STORE_LOCK.md`, `proof/tla_store_lock.json` and
the `inv.toml` WER-39 mechanism note citing the model and the gate.

## Invariants checked (main config)

- `AtMostOneHolder`: `Cardinality(holders) <= 1` — the lock admits one holder at a time.
- `LockConsistent`: `lockExists <=> holders /= {}` — the lock file and holder set agree.
- `ReportAccurate`: `report = lockExists` — `lock_is_held` reports the true lock state.
- `FailedNoMutation`: a refused acquire leaves `lockExists`, `holders`, `report` and the
  oracle unchanged.
- `ReleaseIdempotent`: a release leaves no lock, no holder and a false report; releasing an
  absent lock changes no state.
- `OracleMatches`: the implementation holder set equals the independent count-based
  holder-set oracle.
- `TypeOk`: finite state domains.

## Results

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_store_lock.cfg` | no error | 25 / 8 |
| `weregild_store_lock-mutant-two-holders.cfg` | `Inv` violated (expected) | 2 / 2 |
| `weregild_store_lock-mutant-second-acquire.cfg` | `Inv` violated (expected) | 6 / 6 |
| `weregild_store_lock-mutant-release-while-held.cfg` | `Inv` violated (expected) | 7 / 6 |
| `weregild_store_lock-mutant-release-not-idempotent.cfg` | `Inv` violated (expected) | 4 / 4 |
| `weregild_store_lock-mutant-report-false.cfg` | `Inv` violated (expected) | 2 / 2 |
| `weregild_store_lock-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 2 / 2 |

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of `acquire_lock`,
  `release_lock` and `lock_is_held`; the exclusive-create syscall behavior and the real
  filesystem remain covered by `weregild.store/store_lock_tests.blood`.
- **No concurrent POSIX interleaving.** The exclusive create is modelled as atomic; race
  atomicity of `O_CREAT|O_EXCL` is the OS contract.
- **No split-brain or stale lock recovery.** A crashed holder leaves `<path>.lock` behind
  and deleting it is the caller's decision, outside this model.
- **The lock is advisory.** `save_*` writers never take it, as checked by the store tests.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
