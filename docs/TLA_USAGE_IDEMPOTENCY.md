# TLA+ model — usage ingest idempotency

`WER-13` covers usage event ingestion: ingesting the same event twice counts it
once, a same-id different-payload event is `Conflict` and changes nothing, a fresh
id increments count and total exactly once, and malformed events record nothing.
This model gives `UsageLedger.ingest` and its event-id journal an explicit finite
state-machine check.

`specs/weregild_usage_idempotency.tla` models `weregild/usage.blood`'s
`UsageLedger.ingest` and `UsageLedger.total`:

- `Ingest(i, p)` validates the payload first: an invalid event (`p0`, quantity 0)
  returns `failed` and records nothing;
- an id already in the journal with the same payload returns `duplicate` and
  leaves journal, count and total unchanged;
- an id already in the journal with a different payload returns `conflict` and
  leaves journal, count and total unchanged;
- a fresh valid id appends exactly one `[id, payload]` journal entry and
  increments count by one and total by the payload quantity, returning `accepted`.

The finite abstraction has two event ids (`e1`, `e2`), two valid payloads
(`p1` = 1, `p2` = 2) and one invalid payload (`p0` = 0), a journal of at most
three entries, count bounded at 3 and total bounded at 9.

| File | Role |
| --- | --- |
| `specs/weregild_usage_idempotency.tla` | model: journal, count, total, `Ingest`, the WER-13 invariants |
| `specs/weregild_usage_idempotency.cfg` | main config: idempotent ingest, conflict detection, validation and exact totals enabled |
| `specs/weregild_usage_idempotency-mutant-dup.cfg` | mutant: a duplicate increments count and total again — must fail |
| `specs/weregild_usage_idempotency-mutant-conflict.cfg` | mutant: a conflict overwrites the recorded payload and total — must fail |
| `specs/weregild_usage_idempotency-mutant-dropid.cfg` | mutant: an accepted event does not record its id — must fail |
| `specs/weregild_usage_idempotency-mutant-payload.cfg` | mutant: a same-id different-payload event is treated as `Duplicate` — must fail |
| `specs/weregild_usage_idempotency-mutant-total.cfg` | mutant: an accepted event adds quantity + 1 to the total — must fail |
| `tools/tla_usage_idempotency.sh` | gate: runs all six configs, checks expected verdicts, docs, proof JSON and the WER-13 mechanism note |
| `proof/tla_usage_idempotency.json` | gate record |

## Run

```sh
./tools/tla_usage_idempotency.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work, requires `INVARIANT Inv` in every config, and
requires `docs/TLA_USAGE_IDEMPOTENCY.md`, `proof/tla_usage_idempotency.json` and the
`inv.toml` WER-13 mechanism note citing the model and the gate.

## Invariants checked (main config)

- `AcceptedOnce`: a fresh id appends one `[id, payload]` entry and increments
  count and total exactly once.
- `DuplicateOnce`: a duplicate event leaves journal, count and total unchanged.
- `ConflictDetected`: a valid existing id with a different payload yields
  `Conflict` (the payload is not ignored).
- `ConflictNoMutation`: a conflict leaves journal, count and total unchanged.
- `ConflictRule`: a conflict names a recorded id with a different payload.
- `FailedNoMutation`: an invalid event records nothing.
- `JournalIds`: every journal entry carries a valid event id.
- `JournalUnique`: no event id is recorded twice.
- `CountMatches`: count equals the number of journal entries.
- `TotalMatches`: total equals the sum of stored payload quantities.
- `TypeOk`: journal length, count and total stay inside their bounds.

## Results (2026-12-31, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_usage_idempotency.cfg` | no error | 475 / 79 |
| `weregild_usage_idempotency-mutant-dup.cfg` | `Inv` violated (expected) | 8 / 8 |
| `weregild_usage_idempotency-mutant-conflict.cfg` | `Inv` violated (expected) | 10 / 10 |
| `weregild_usage_idempotency-mutant-dropid.cfg` | `Inv` violated (expected) | 2 / 2 |
| `weregild_usage_idempotency-mutant-payload.cfg` | `Inv` violated (expected) | 10 / 10 |
| `weregild_usage_idempotency-mutant-total.cfg` | `Inv` violated (expected) | 2 / 2 |

Each mutant trips its intended property: dup trips `DuplicateOnce` (and
`CountMatches`/`TotalMatches`); conflict trips `ConflictNoMutation`; dropid trips
`AcceptedOnce` and `JournalIds`; payload trips `ConflictDetected` and
`DuplicateOnce`; total trips `AcceptedOnce` and `TotalMatches`.

No new implementation defect was found; the model confirms WER-13 and pins five
plausible regressions of `UsageLedger.ingest`.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of
  `UsageLedger.ingest` and `UsageLedger.total`; decimal scale equivalence
  (`2.50` vs `2.500`), metric/window aggregation and rating tiers stay with the
  WER-13 tests and the SMT obligation.
- **Small domain.** Two ids, three payloads and small counter bounds; this is a
  bounded exhaustive check, not a proof for arbitrary ledgers.
- **Sequential host.** One serialized ledger, matching `docs/LIMITS.md`'s
  no-concurrency contract; concurrent writers are outside the model.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
