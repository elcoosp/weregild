# TLA+ model — store atomic replacement

`WER-26` covers durable store replacement: a save writes the new image to a sibling
temporary file, syncs it, and atomically renames it over the target, so a crash at any
point leaves the target holding either the old image or the new image, never a torn file,
and a successful save leaves no temporary file behind.

`specs/weregild_store_atomic.tla` models weregild's save path (`std.sys.Fs.write_durable`
with `std.os.SyncMode.Stable`):

- the target bytes are a raw header slot (`ok` / `missing`) and a body slot (`old` / `new` /
  `partial`), the sibling temporary file is `absent` / `partial` / `complete` / `synced`,
  and a `phase` token steps through `idle`, `writing`, `written`, `synced`, `saved`,
  `crashed` and `recovered`;
- `WriteTempPartial`, `WriteTempComplete`, `SyncTemp` and `Rename` model the write-to-temp
  + sync + atomic-rename sequence; `Rename` requires a synced temp file, installs the new
  image atomically and removes the temp file;
- `Crash` can fire from any pre-save phase, before the write, after a partial write, after
  the write completes, after sync or after the rename, leaving durable storage unchanged;
- `Recover` discards any stale temp file and records the independent recovery oracle's view
  of the target.

The finite abstraction has two header values, three body values, four temp-file values,
seven phases, and an oracle view in `{"unset", "old", "new", "torn"}`.

| File | Role |
| --- | --- |
| `specs/weregild_store_atomic.tla` | model: durable target/temp slots, crash points, recovery and the WER-26 invariants |
| `specs/weregild_store_atomic.cfg` | main config: atomic write/sync/rename with crash and recovery |
| `specs/weregild_store_atomic-mutant-rename-early.cfg` | mutant: rename fires while the temp is partial — must fail |
| `specs/weregild_store_atomic-mutant-in-place-overwrite.cfg` | mutant: save truncates and overwrites the target in place — must fail |
| `specs/weregild_store_atomic-mutant-temp-left.cfg` | mutant: rename leaves the temp file behind after success — must fail |
| `specs/weregild_store_atomic-mutant-lost-old.cfg` | mutant: a crash before rename removes the old target — must fail |
| `specs/weregild_store_atomic-mutant-torn-visible.cfg` | mutant: the partial temp write becomes visible at the target — must fail |
| `specs/weregild_store_atomic-mutant-oracle-non-identity.cfg` | mutant: the recovery oracle always reports the old image — must fail |
| `tools/tla_store_atomic.sh` | gate: runs all seven configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-26 mechanism note |
| `proof/tla_store_atomic.json` | gate record |

## Run

```sh
./tools/tla_store_atomic.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both guards, requires TLC exit 12 on each
invariant violation, and requires `docs/TLA_STORE_ATOMIC.md`,
`proof/tla_store_atomic.json` and the `inv.toml` WER-26 mechanism note citing the model and
the gate.

## Invariants checked (main config)

- `NeverTorn`: `rawBody /= "partial"` — no partial (torn) image is ever visible at the target.
- `NeverMissingHeader`: `rawHeader = "ok"` — the target header is always intact.
- `SuccessfulSave`: after a successful save the target is `new`.
- `TempAbsentOnSuccess`: `phase = "saved" => temp = "absent"` — no temp file survives a successful save.
- `CrashRecoverySafe`: after recovery the target is `old` or `new`, never torn.
- `OracleAgrees`: the independent recovery oracle `OracleClassify` agrees with the target
  content marker after recovery; `OracleNonIdentity` (always `old`) proves it is not an
  identity copy.
- `TypeOk`: finite state domains.

## Results

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_store_atomic.cfg` | no error | 15 / 12 |
| `weregild_store_atomic-mutant-rename-early.cfg` | `Inv` violated (expected) | 5 / 5 |
| `weregild_store_atomic-mutant-in-place-overwrite.cfg` | `Inv` violated (expected) | 3 / 3 |
| `weregild_store_atomic-mutant-temp-left.cfg` | `Inv` violated (expected) | 10 / 9 |
| `weregild_store_atomic-mutant-lost-old.cfg` | `Inv` violated (expected) | 3 / 3 |
| `weregild_store_atomic-mutant-torn-visible.cfg` | `Inv` violated (expected) | 2 / 2 |
| `weregild_store_atomic-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 15 / 12 |

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of the write-temp
  + sync + rename protocol; the real syscall path and filesystem behavior remain covered by
  `weregild.store/store_tests.blood` and `weregild.store/store_adversarial_tests.blood`.
- **No torn device-level power loss.** The rename atomicity is modelled as one atomic step;
  real rename atomicity and durability are the OS/filesystem contract.
- **No concurrent savers.** One writer at a time is assumed; the store lock is modelled
  separately under `WER-39` in `specs/weregild_store_lock.tla`.
- **Temp cleanup is best effort.** The model discards a stale temp file on recovery, which
  is the recovery action; stale temp leftovers from a crash are tolerated by loaders, as
  checked by the store tests.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
