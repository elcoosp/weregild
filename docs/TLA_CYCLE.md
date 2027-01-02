# TLA+ model — cycle geometry and subscription status

`WER-24` covers `weregild.subscription.Cycle` day geometry and the subscription status
machine. This model gives both a finite exhaustive state-machine check against a
structurally independent geometry oracle and an independent transition oracle.

`specs/weregild_cycle.tla` models `weregild/subscription.blood`:

- the day domain is `-C..C` with saturation bound `C` (mirroring the `i64` range: a span
  beyond `C` clamps to `C` and a reversed extreme clamps to `-C`), and `Cycles` holds
  every `[start_day, end_day]` pair over that domain, including direct struct literals
  that bypass `Cycle.new`;
- `NewValid(c)` is the `Cycle.new` acceptance relation (`end_day >= start_day` and span
  at most `C`), so valid cycles get exact geometry while extreme literals saturate;
- `ImplDays`, `ImplOverlap` and `ImplContains` mirror `Cycle.days` (saturating
  subtraction), `Cycle.overlap` (max start to min end, zero when disjoint, saturating
  subtraction) and `Cycle.contains` (`start_day <= day < end_day`);
- the status machine has `Trialing`, `Active` and `Canceled` with `trial`, `activate`
  and `cancel` commands; each command sets its target status unconditionally from any
  prior status (`trial -> Trialing`, `activate -> Active`, `cancel -> Canceled`),
  matching `weregild.model.ref_status_transition`; `ImplNext` is an if-else ladder;
- `SaturationBound`, `SaturationExact` and `ExtremesSaturate` prove saturating
  subtraction stays inside `-C..C`, equals the clamp of `end_day - start_day` (never wraps)
  and maps `(-C, C)` to `C`, `(C, -C)` to `-C` and `(C, C)` to `0`.

The oracle lives in its own `(* ORACLE-BEGIN *)` / `(* ORACLE-END *)` block and is
structurally independent: `ODayWalk` builds a cycle's day set by stepping from `start_day`
by `+1` until `end_day` using equality and cardinality caps only, `ODaySet` is that set,
`ODaysVal` is its cardinality, `OContainsVal` is set membership, `OOverlapVal` is the
cardinality of the set intersection, `OValid` is reachability in `0..C` successor steps
(the `Cycle.new` acceptance relation) and `OStatuses`/`OracleTransitions`/`OracleNext`
are the oracle's own status set and explicit `(status, command, next)` table. The block
uses no subtraction, no quotient or remainder, and calls no implementation helper, table
or domain. `OracleAgreement` bundles `ValidOracleAgreement` (implementation and oracle
acceptance relations coincide) with the day, containment and overlap agreement clauses on
oracle-valid cycles. `OracleNonIdentity` shifts `ODaysVal` by one, proving the agreement
invariants are not identity copies.

| File | Role |
| --- | --- |
| `specs/weregild_cycle.tla` | model: finite cycles and days, saturating geometry, status transitions, ORACLE block and the WER-24 invariants |
| `specs/weregild_cycle.cfg` | main config: all invariants, oracle agreement, saturation and the allowed command-determined transitions |
| `specs/weregild_cycle-mutant-days-off-by-one.cfg` | mutant: days adds one day — must fail |
| `specs/weregild_cycle-mutant-overlap-inverted.cfg` | mutant: disjoint cycles report a value and overlapping cycles report zero — must fail |
| `specs/weregild_cycle-mutant-contains-wrong.cfg` | mutant: contains includes `end_day` and excludes `start_day` — must fail |
| `specs/weregild_cycle-mutant-saturate-wrap.cfg` | mutant: saturation wraps instead of clamping — must fail |
| `specs/weregild_cycle-mutant-wrong-target.cfg` | mutant: `activate` and `cancel` swap target statuses — must fail |
| `specs/weregild_cycle-mutant-noop-cancel.cfg` | mutant: `cancel` leaves the prior status unchanged — must fail |
| `specs/weregild_cycle-mutant-newvalid-too-strict.cfg` | mutant: `Cycle.new` rejects zero-length and full-span cycles — every other invariant holds, so only `OracleAgreement` catches it; missed by the previous model — must fail |
| `specs/weregild_cycle-mutant-oracle-non-identity.cfg` | mutant: the day oracle is off by one — must fail |
| `tools/tla_cycle.sh` | gate: runs all nine configs, checks expected verdicts (TLC exit 12), self-tests the zero-work, missing-INVARIANT, oracle-independence and oracle load-bearing guards, and checks docs, proof JSON and the WER-24 mechanism note |
| `proof/tla_cycle.json` | gate record |

## Run

```sh
bash tools/tla_cycle.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). TLC exits 12 on an invariant violation. It fails on zero work, requires
`INVARIANT Inv` in every config, and requires `docs/TLA_CYCLE.md`, `proof/tla_cycle.json`
and the `inv.toml` WER-24 mechanism note citing the model and the gate. It self-tests that
the zero-work and missing-INVARIANT guards fail, that the oracle-independence guard rejects
an oracle that calls an implementation helper or uses subtraction, and that `OracleAgreement`
is load-bearing: the newvalid-too-strict mutant fails with the clause and model-checks clean
once the clause is removed from `Inv`.

Expected output: `tla gate: OK (9 configs, model .../specs/weregild_cycle.tla)`, with
`main` reporting no error and all eight mutants exiting 12 on `Invariant Inv is violated`.

## Invariants checked (main config)

- `TypeOk`, `DaysInclusiveExclusive`, `DaysBounds`, `OverlapRange`, `OverlapSymmetry`,
  `OverlapDisjointZero`, `SaturationBound`, `SaturationExact`, `ExtremesSaturate`.
- `AllowedTransitionsOnly`, `CommandTargets`, `StatusProgression`: the status machine
  against the oracle transition table.
- `OracleAgreement`: `ValidOracleAgreement` plus the day, containment and overlap
  agreement clauses.

## Results (2027-01-02, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| main | No error | 7581762 / 2753 |
| mutant-days-off-by-one | Inv violated (initial state) | 1 / 1 |
| mutant-overlap-inverted | Inv violated (initial state) | 1 / 1 |
| mutant-contains-wrong | Inv violated (initial state) | 1 / 1 |
| mutant-saturate-wrap | Inv violated (initial state) | 1 / 1 |
| mutant-wrong-target | Inv violated (initial state) | 1 / 1 |
| mutant-noop-cancel | Inv violated (initial state) | 1 / 1 |
| mutant-newvalid-too-strict | Inv violated (initial state) | 1 / 1 |
| mutant-oracle-non-identity | Inv violated (initial state) | 1 / 1 |
