# TLA+ model — accounts-receivable ageing

`WER-40` covers how `weregild.aging` counts calendar days and buckets outstanding
balances into the five fixed ageing buckets. This model gives that snapshot a finite
state-machine check against an independent calendar-day and bucket oracle.

`specs/weregild_ageing.tla` models `weregild/aging.blood` (`days_past_due`, `aging`):

- dates are proleptic-Gregorian `(year, month, day)` records validated by month length and
  leap year (months 1..12, year 1..9999, February taking 29 only in a leap year);
- `ImplDaysPastDue(due, as_of)` uses Howard Hinnant's civil-day count (days since
  1970-01-01); the oracle computes `OracleSerial` from a year-serial count from year 1
  plus a month-start table, so the two day formulas are independently derived;
- `ImplBucket(days)` is an if-else ladder over `days <= 0`, `<= 30`, `<= 60`, `<= 90`,
  else `90+`; `OracleBucket(days)` searches an explicit range table;
- `aging` refuses a malformed date, a negative gross or paid amount, or `paid > gross`
  (negative outstanding), counts a fully paid item with zero outstanding, and returns
  five fixed-order buckets whose outstanding totals sum to `total_minor`.

The finite abstraction is a deterministic scan over 21 scenarios: the empty list,
the 0/1/30/31/60/61/90/91 bucket edges, month and year boundaries, leap days
(2024, 2000, 2100), future due dates (negative days), partial and fully paid invoices,
negative outstanding and negative amounts, malformed dates, and the extreme years
0001 and 9999. `WrongOracle` adds one to the oracle day count, proving
`DaysOracleAgreement` and `OracleReportAgreement` are not identity copies.

| File | Role |
| --- | --- |
| `specs/weregild_ageing.tla` | model: dates, day count, buckets, report, oracle, WER-40 invariants |
| `specs/weregild_ageing.cfg` | main config: all invariants, oracle agreement, refusals and totals |
| `specs/weregild_ageing-mutant-off-by-one-day.cfg` | mutant: `days_past_due` adds one day — must fail |
| `specs/weregild_ageing-mutant-wrong-bucket-edge.cfg` | mutant: day 31 falls into 1-30 — must fail |
| `specs/weregild_ageing-mutant-negative-outstanding.cfg` | mutant: `paid > gross` is accepted — must fail |
| `specs/weregild_ageing-mutant-missing-bucket.cfg` | mutant: the 90+ bucket is missing — must fail |
| `specs/weregild_ageing-mutant-sum-mismatch.cfg` | mutant: `total_minor` is one above the bucket sum — must fail |
| `specs/weregild_ageing-mutant-wrong-oracle.cfg` | mutant: the oracle is off by one — must fail |
| `tools/tla_ageing.sh` | gate: runs all seven configs, checks expected verdicts, docs, proof JSON and the WER-40 mechanism note |
| `proof/tla_ageing.json` | gate record |

## Run

```sh
./tools/tla_ageing.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). TLC exits 12 on an invariant violation. It fails on zero work, requires
`INVARIANT Inv` in every config, and requires `docs/TLA_AGEING.md`,
`proof/tla_ageing.json` and the `inv.toml` WER-40 mechanism note citing the model
and the gate. It also self-tests that the zero-work and missing-INVARIANT guards fail.

## Invariants checked (main config)

- `TypeOk`: state domains and report shape.
- `DaysOracleAgreement`: implementation day counts equal the independent oracle.
- `DaysSign`: `due < as_of` gives a positive count, `due > as_of` a negative count,
  and `due = as_of` zero.
- `DaysBounds`: day counts stay inside the finite date-range bound.
- `BucketEdges`: days 0, 1, 30, 31, 60, 61, 90 and 91 hit current, 1-30, 1-30,
  31-60, 31-60, 61-90, 61-90 and 90+.
- `BucketOracleAgreement`: implementation bucket equals the oracle bucket.
- `OracleReportAgreement`: an accepted report equals the oracle report exactly.
- `MalformedRejected`: an invalid due date or `as_of` is refused.
- `NegativeRejected`: negative gross/paid or negative outstanding is refused.
- `AcceptedCorrect`: a valid scenario is accepted.
- `NegativeOutstandingOk`: every accepted item has outstanding >= 0.
- `FullyPaidZero`: a fully paid item contributes zero outstanding.
- `FiveBuckets`, `FixedOrder`: the report has five buckets with the fixed labels in order.
- `SumIdentity`, `CountIdentity`, `TotalConservation`: the bucket outstanding totals sum
  exactly to `total_minor`, the counts sum to the item count, and `total_minor` equals
  the sum of item outstandings.

## Results (2027-01-01, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| main | no error | 22 / 21 |
| mutant-off-by-one-day | Inv violated | 2 / 2 |
| mutant-wrong-bucket-edge | Inv violated | 2 / 2 |
| mutant-negative-outstanding | Inv violated | 9 / 9 |
| mutant-missing-bucket | Inv violated (initial state) | 1 / 1 |
| mutant-sum-mismatch | Inv violated (initial state) | 1 / 1 |
| mutant-wrong-oracle | Inv violated | 2 / 2 |

## Scope and caveats

The model abstracts the ISO string parsing into validated `(year, month, day)` records,
so it checks the calendar arithmetic, bucket boundaries, refusals and bucket-sum
identities over its finite scenario list rather than an arbitrary invoice list. The
unbounded-count bucket conservation is also covered by Z3 (`proof/smt/wer40_aging_bound.smt2`)
and the wire codec by `weregild/aging_wire_tests.blood`. `docs/TLA_PRORATION.md` and
`docs/TLA_SETTLEMENT.md` cover sibling numeric and settlement models.
