# TLA+ model — totality / no public API traps

`WER-17` requires that no public API traps on bad input: every failure is one of the
declared `fails { ... }` errors, and no unchecked indexing or division by zero sits on a
reachable path. This model covers the guard and validation decision logic of the public
API that is most exposed to bad input: `Money.div`, `Money.minor`,
`proration.prorate`, `Cycle.new`, `Cycle.days`, `Cycle.overlap`,
`UsageEvent.validate`, the empty-tier guards of `usage.rate` and `usage.sum_lines`,
`FxTable.custom`, `FxTable.lookup` + `fx.to_target`, and `einvoice.valid_issue_date`.
It scans a finite domain of boundary calls (i64 extremes, zero divisors, negative day
counts, empty tier tables, bad FX tables, calendar boundary dates) and checks every
call against an independent oracle.

`specs/weregild_totality.tla` models the decision logic faithfully:

- `Money.div` with divisor 0 fails `std.DivByZero` (declared), never traps;
- `Money.minor` fails `std.Overflow` for `hi != 0`, `lo > 2^63` and `lo == 2^63` with
  a positive sign, and maps `lo == 2^63` with a negative sign to `i64.MIN`;
- `proration.prorate` fails `std.Malformed` on a negative kept/total day count and
  `std.DivByZero` when `total_days == 0`;
- `Cycle.new` fails `std.Malformed` for `end < start` and for a length overflowing
  `i64`; `Cycle.days` and `Cycle.overlap` saturate instead of trapping, while a disjoint
  overlap is zero;
- `UsageEvent.validate` returns the declared `EmptyId`, `EmptyMetric` and
  `NonPositiveQuantity` errors;
- `usage.rate` and `usage.sum_lines` fail `std.Malformed` on an empty tier table before
  indexing `tiers[0]` or `tiers[n - 1]`;
- `FxTable.custom` fails `std.Malformed` on an empty or oversized table, bad code,
  non-positive rate and duplicate code;
- `FxTable.lookup` + `fx.to_target` fail `std.Malformed` on a missing currency and
  `std.DivByZero` on a zero rate;
- `einvoice.valid_issue_date` checks length 10, separators, digits, year 1..9999,
  month 1..12 and the calendar day limit including the century leap rule.

The finite call domain is built from deterministic grids: 9 `money_div` cases
(`d` in -1..1), 20 `Money.minor` boundary cases (`lo`, `hi`, sign), 16 `prorate`
day pairs, 25 `Cycle.new` and 25 `Cycle.days` endpoint pairs, 256 `Cycle.overlap`
endpoint pairs, all 8 `UsageEvent.validate` flag combinations, 12 `usage.rate` cases,
9 `usage.sum_lines` cases, 32 `FxTable.custom` cases, 4 `to_target` lookup/rate cases
and 18 calendar boundary dates (leap, century, invalid month/day, wrong length and
separator). Every reachable call is scanned once by a deterministic index; the main
config explores 435 states (434 distinct).

The independent oracle never reads the implementation mutants. `OracleDecision`
re-derives the expected outcome for every operation from a separate decision function;
for `einvoice.valid_issue_date` it uses an independent 12-entry month-length sequence
and a differently arranged leap-year rule. The `WrongOracle` mutant perturbs the
oracle, proving the agreement invariants are not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_totality.tla` | model: 12 public operation models, finite boundary domain, independent oracle and WER-17 invariants |
| `specs/weregild_totality.cfg` | main config: no mutants enabled |
| `specs/weregild_totality-mutant-divzero-guard.cfg` | mutant: remove the zero-divisor guard (trap) — must fail |
| `specs/weregild_totality-mutant-cast-unchecked.cfg` | mutant: remove the `Money.minor` range guards (trap) — must fail |
| `specs/weregild_totality-mutant-cycle-inverted-accepted.cfg` | mutant: accept an inverted cycle (oracle) — must fail |
| `specs/weregild_totality-mutant-cycle-overflow-accepted.cfg` | mutant: accept an overflowing cycle length — must fail |
| `specs/weregild_totality-mutant-saturate-wrap.cfg` | mutant: non-saturating subtraction (i64 trap) — must fail |
| `specs/weregild_totality-mutant-tiers-unchecked-index.cfg` | mutant: index `tiers[0]` on an empty tier table (trap) — must fail |
| `specs/weregild_totality-mutant-usage-validate-weak.cfg` | mutant: accept an empty usage event id — must fail |
| `specs/weregild_totality-mutant-fx-custom-duplicate.cfg` | mutant: accept duplicate custom rate codes — must fail |
| `specs/weregild_totality-mutant-fx-unwrap-none.cfg` | mutant: unwrap a missing currency lookup (trap) — must fail |
| `specs/weregild_totality-mutant-einvoice-wrong-leap.cfg` | mutant: wrong century leap rule — must fail |
| `specs/weregild_totality-mutant-oracle-non-identity.cfg` | mutant: the independent oracle is perturbed (non-identity) — must fail |
| `tools/tla_totality.sh` | gate: runs all twelve configs, checks expected verdicts, docs, proof JSON and the WER-17 mechanism note |
| `proof/tla_totality.json` | gate record |

## Invariants

The main config checks `Inv`:

- `TypeOk` — state domains are finite and bounded;
- `NoTrap` — no modelled public call ever traps;
- `ErrorsDeclared` — every failure is in that operation's declared `fails` set;
- `NoDivByZero` — every zero-divisor scenario yields `std.DivByZero`;
- `NoUncheckedIndex` — empty tier tables yield `std.Malformed` and never index;
- `OracleAgreement` — implementation verdict equals the independent oracle verdict.

## Run

```sh
./tools/tla_totality.sh
```

The gate uses the pinned sTLA+ release runner at `tools/tla/tlc.sh` (sTLA+ v1.14.0 /
TLC 2026.12.16). TLC exits 12 on an invariant violation; the gate fails when any config
generates zero states, when any config lacks `INVARIANT Inv`, and self-tests both guards.
