# TLA+ model — cycle geometry and subscription status

`WER-24` covers `weregild.subscription.Cycle` day geometry and the subscription status
machine. This model gives both a finite exhaustive state-machine check against independent
geometry and transition oracles.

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

The independent geometry oracle never copies the implementation predicates: `OracleDays`
counts days one step at a time by recursion, `OracleContains` searches an explicit offset
range `0..C-1`, and `OracleOverlap` is the cardinality of the intersection of those oracle
day sets rather than a min/max formula. The independent status oracle is the explicit
`OracleTransitions` table of every `(status, command, next)` triple. `OracleNonIdentity`
shifts `OracleDays` by one, proving the agreement invariants are not identity copies.

| File | Role |
| --- | --- |
| `specs/weregild_cycle.tla` | model: finite cycles and days, saturating geometry, status transitions, independent oracles and the WER-24 invariants |
| `specs/weregild_cycle.cfg` | main config: all invariants, oracle agreement, saturation and the allowed command-determined transitions |
| `specs/weregild_cycle-mutant-days-off-by-one.cfg` | mutant: days adds one day — must fail |
| `specs/weregild_cycle-mutant-overlap-inverted.cfg` | mutant: disjoint cycles report a value and overlapping cycles report zero — must fail |
| `specs/weregild_cycle-mutant-contains-wrong.cfg` | mutant: contains includes `end_day` and excludes `start_day` — must fail |
| `specs/weregild_cycle-mutant-saturate-wrap.cfg` | mutant: saturation wraps instead of clamping — must fail |
| `specs/weregild_cycle-mutant-wrong-target.cfg` | mutant: `activate` and `cancel` swap target statuses — must fail |
| `specs/weregild_cycle-mutant-noop-cancel.cfg` | mutant: `cancel` leaves the prior status unchanged — must fail |
| `specs/weregild_cycle-mutant-oracle-non-identity.cfg` | mutant: the day oracle is off by one — must fail |
| `tools/tla_cycle.sh` | gate: runs all eight configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-24 mechanism note |
| `proof/tla_cycle.json` | gate record |

## Run

```sh
bash tools/tla_cycle.sh
```

Expected output: `tla gate: OK (8 configs, model .../specs/weregild_cycle.tla)`, with
`main` reporting no error and all seven mutants exiting 12 on `Invariant Inv is violated`.
