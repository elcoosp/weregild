# TLA+ model — EU-27 VAT table validity

`WER-11` covers the EU-27 VAT table: unique member-state codes, in-range basis points,
category and treatment rate selection, and `gross = net + tax` with zero tax and the
treatment tag for reverse charge, export and exemption. This model checks the table and
the tax application against an independent oracle.

`specs/weregild_vat.tla` models `weregild/vat.blood` (`EU27`, `rule_for`,
`effective_rate`, `row_valid`, `table_valid`) and `weregild/tax.blood` (`tax_on`, `apply`):

- the table has 27 rows, each with a member-state `code` and integer basis points for the
  standard, reduced, super-reduced and parking rates;
- a row is valid when the standard rate is in `1..5000` bps, every optional rate is at
  most the standard rate, and the super-reduced rate never exceeds the reduced rate; the
  27 row codes are distinct and equal the EU-27 code set;
- a category selects one rate (`Standard`, `Reduced`, `SuperReduced`, `Parking`, `Zero`,
  `Exempt`); a zero optional rate means that category has no rate, and such transactions
  are marked unavailable rather than silently zero-rated;
- reverse charge, export and exemption force a zero rate and carry their treatment tag;
- a missing optional rate is unavailable (not a silent 0%) and availability agrees with an
  independent oracle predicate;
- `tax = round_half_even(net * bps / 10000)` and `gross = net + tax`.

The finite abstraction covers all 27 member states x 6 categories x 5 treatments x 15 net
amounts (`0..100`), scanned by a deterministic index counter, so every reachable state is
one transaction input with its rate, tax, gross and tag. The independent oracle computes
the tax by choosing the integer quotient of `net * bps / 10000` that is nearest in absolute
distance with ties to even over a bounded candidate range, and keeps its own rate and tag
maps rather than reusing the implementation predicate.

| File | Role |
| --- | --- |
| `specs/weregild_vat.tla` | model: EU-27 rows, row/category lookup, tax and gross, oracle, WER-11 invariants |
| `specs/weregild_vat.cfg` | main config: table validity, arithmetic and oracle agreement |
| `specs/weregild_vat-mutant-duplicate-code.cfg` | mutant: row 2 reuses row 1's code — must fail |
| `specs/weregild_vat-mutant-out-of-range-bps.cfg` | mutant: row 1 standard rate is 5001 bps — must fail |
| `specs/weregild_vat-mutant-gross-off-by-one.cfg` | mutant: `gross = net + tax + 1` — must fail |
| `specs/weregild_vat-mutant-reverse-charge-taxable.cfg` | mutant: reverse charge uses the country rate — must fail |
| `specs/weregild_vat-mutant-export-taxable.cfg` | mutant: export uses the country rate — must fail |
| `specs/weregild_vat-mutant-exempt-taxable.cfg` | mutant: exemption uses the country rate — must fail |
| `specs/weregild_vat-mutant-missing-rate-zero.cfg` | mutant: an absent optional rate becomes available at 0% — must fail |
| `specs/weregild_vat-mutant-missing-tag.cfg` | mutant: zero-rated treatments lose their tag — must fail |
| `specs/weregild_vat-mutant-wrong-rounding.cfg` | mutant: tax truncates instead of rounding half-even — must fail |
| `specs/weregild_vat-mutant-wrong-oracle.cfg` | mutant: the oracle itself is off by one (non-identity oracle) — must fail |
| `tools/tla_vat.sh` | gate: runs all eleven configs, checks expected verdicts, docs, proof JSON and the WER-11 mechanism note |
| `proof/tla_vat.json` | gate record |

## Run

```sh
./tools/tla_vat.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). TLC exits 12 on an invariant violation. It fails on zero work, requires
`INVARIANT Inv` in every config, and requires `docs/TLA_VAT.md`, `proof/tla_vat.json` and
the `inv.toml` WER-11 mechanism note citing the model and the gate. It also self-tests
that the zero-work and missing-INVARIANT guards fail.

## Invariants checked (main config)

- `UniqueCodes`: 27 distinct row codes, equal to the EU-27 member-state code set.
- `RangeOk`: standard in `1..5000` bps, optional rates at most the standard rate,
  super-reduced at most the reduced rate.
- `GrossConsistent`: `gross = net + tax`.
- `ZeroTaxTagged`: reverse charge, export and exemption each yield `tax = 0`, `bps = 0`
  and their own treatment tag, checked per treatment independently of the oracle predicate.
- `AvailabilityOk`: a result exists exactly when the member-state row exists and the
  category has a rate (or the treatment is zero-rated), checked against an independent
  availability oracle; a missing optional rate is never silently 0%.
- `TagOk`: every result carries its treatment tag.
- `OracleAgreement`: rate, tax, gross and tag equal the independent oracle.
- `TypeOk`: state domains and bounds.

## Results (2027-01-01, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| main | no error | 12151 / 12150 |
| mutant-duplicate-code | Inv violated (initial state) | 1 / 1 |
| mutant-out-of-range-bps | Inv violated (initial state) | 1 / 1 |
| mutant-gross-off-by-one | Inv violated (initial state) | 1 / 1 |
| mutant-reverse-charge-taxable | Inv violated | 16 / 16 |
| mutant-export-taxable | Inv violated | 46 / 46 |
| mutant-exempt-taxable | Inv violated | 61 / 61 |
| mutant-missing-rate-zero | Inv violated | 151 / 151 |
| mutant-missing-tag | Inv violated | 16 / 16 |
| mutant-wrong-rounding | Inv violated | 4 / 4 |
| mutant-wrong-oracle | Inv violated (initial state) | 1 / 1 |
