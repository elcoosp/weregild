# weregild — external differential oracle (T4 residue)

Snapshot: 2026-12-28, Blood `0.0.25`. Machine-readable record:
`proof/oracle_diff.json`. Fixture: `fixtures/goldens.json`. Test lane:
`weregild/oracle_tests.blood`. Generator: `tools/gen_goldens.py`.

## What this is

The SMT proofs (`docs/SMT_PROOFS.md`) are mathematical statements about the
encoded integer models. The reference-model differentials (`proof/wer*.json`,
`weregild.model/model_tests.blood`) compare the fast kernels against
`weregild.model`, which shares the same arithmetic design assumptions. This lane
adds a third, independent check at **T4** (justified residue): a bounded
counterexample search against an external implementation written in Python using
the standard library `decimal` module plus exact `Fraction` arithmetic.

The oracle is independent of the Blood codebase: it does not import, call, or
mirror `pkg/decimal`, `weregild.model`, or the weregild kernels. Both sides
start from the same input data and are compared on exact `Money.format` strings
(`"EUR 12.34"`, `"JPY 160"`, `"KWD 0.496"`). Any disagreement is a concrete
counterexample for the invariant named below.

The oracle does not prove the invariants; it searches for counterexamples in a
fixed bounded grid. It is deliberately the weakest tier and is kept alongside
T0–T3 evidence as extra confidence, not as a replacement for them.

## Invariants covered

| INV | Kernel under test | Oracle grid |
|---|---|---|
| WER-06 | `tax.tax_on`, `tax.tax_from_gross` | bps `{0,500,1900,2000,2500,10000}` x minor `-500..=500` step 7 x `{EUR,JPY,KWD}` x all 7 rounding modes |
| WER-12 | `proration.prorate` | totals `{1,3,7,30,365}` x kept `0..=total` step 13 x amount minor `0..=1000` step 97 x `{EUR,JPY,KWD}` x all 7 modes |
| WER-07 | `money.Money.allocate` | 11 signed totals x 6 weight vectors (`[1]`, `[1,1,1]`, `[1,2,3]`, `[0,1,1]`, `[3,1,4,1,5]`, `[7,11,13,17]`) x `{EUR,JPY,KWD}` |
| WER-14 | `fx.eur_to` EUR → USD / JPY / KWD | 11 EUR minor amounts x 3 target currencies x all 7 modes, using the reference rates in `weregild/fx.blood` |
| WER-23 | `usage.rate` | 45 tier plans (caps shapes `[3,None]`, `[7,None]`, `[3,7,None]` with every price assignment from `{0,100,250}` minor) x `{Graduated,Volume}` x quantities `0..=12` x `{EUR,JPY,KWD}`; expected per-tier lines and total |
| WER-24 | `subscription.Cycle.days`, `.overlap`, `.contains` | 48 half-open cycles (starts `{-10,-3,0,1,7,30,31,100}` x lengths `{0,1,7,30,31,365}`), all 48 x 48 ordered overlap pairs, and 48 cycles x 18 probe days |
| WER-01 | `invoice.LineItem.net/tax/gross`, `invoice.Invoice.totals` | 240 price/quantity/VAT line combos (`price` minor `-50..=500` step 37, quantity `{0,1,2,3.5}`, `vat_bps` `{0,500,1900,2000}`) in each of `{EUR,JPY,KWD}` plus 120 deterministic 2-4 line invoices; line net/tax/gross and invoice subtotal/tax/total with `ROUND_HALF_EVEN` |

Recorded totals: **52,116** entries, **0** failures
(`tax_on` 18,018; `tax_from_gross` 18,018; `prorate` 8,085; `allocate` 198;
`fx` 231; `usage` 3,510; `cycles` 48; `overlaps` 2,304; `contains` 864;
`invoices` 840 with 1,080 lines).

The seven rounding modes are `HalfEven`, `HalfAwayFromZero`,
`HalfTowardZero`, `TowardZero`, `AwayFromZero`, `Ceiling`, `Floor`. The Python
mapping is `ROUND_HALF_EVEN`, `ROUND_HALF_UP`, `ROUND_HALF_DOWN`,
`ROUND_DOWN`, `ROUND_UP`, `ROUND_CEILING`, `ROUND_FLOOR`. Every Python decimal
quotient is cross-checked against exact `Fraction` rounding inside the
generator, so a precision artefact in a decimal division cannot enter a fixture.

Allocation has no rounding mode: the generator uses exact Python integers for
the largest-remainder (Hamilton) split, with leftover units assigned by
descending remainder and ties to the earlier index, matching the documented
`decimal.Decimal.allocate` rule. Generated shares are asserted to sum exactly to
the signed total.

`Money` amounts always carry the currency's minor-unit digits: EUR/USD 2,
JPY 0, KWD 3. The fixture therefore also exercises zero-decimal and
three-decimal rounding boundaries, plus negative amounts and ties.

## How the fixture is read

`weregild` is a pure library (`caps: []`, no I/O). Its package manifest grants
`test_caps: [.Fs, .Env]` for tests, so `weregild/oracle_tests.blood` reads
`fixtures/goldens.json` at test time through `std.sys.Fs` inside a
`provide { std.sys.SystemFs, std.sys.SystemEnv }` block and decodes it with
`std.json`. No fixture is compiled into library code and no generated Blood
constants live in the package. If the process runs from the package directory,
the test falls back to `../fixtures/goldens.json`.

The fixture schema (schema `2`) has nine arrays — `tax`, `prorate`,
`allocate`, `fx`, `usage`, `cycles`, `overlaps`, `contains`, `invoices` — plus
the declared counts (`tax_on`, `tax_from_gross`, `prorate`, `allocate`, `fx`,
`usage`, `cycles`, `overlaps`, `contains`, `invoices`, `invoice_lines`,
`total`). Monetary expectations are bare exact decimal strings compared against
the currency-prefixed `Money.format` of the kernel result; cycle geometry
expectations are exact integers or booleans.

## Regenerating

```sh
python3 tools/gen_goldens.py
```

The generator is deterministic: fixed loops, fixed seed-free grids, no
timestamps, sorted insertion order, `indent=1`, and fixed key order produce
byte-identical output on repeated runs. It writes `fixtures/goldens.json` and
prints the entry counts.

Then run the differential tests:

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood --db /tmp/wg-W1-db test weregild/oracle_tests.blood
```

The test fails if the fixture is missing, malformed, truncated, or if any
entry disagrees with the kernel; it also checks that each array length and
count matches the fixture's declared `counts` so a partial grid cannot silently
shrink coverage.

## Relation to the z3 proofs and model differentials

- **z3 SMT (`proof/smt/`, `docs/SMT_PROOFS.md`)** proves unbounded integer
  properties of the rounding, allocation and proration rules (for example
  `0 <= round(A*K/T) <= A`, single-rounding error bounds, allocation
  conservation for n=2..4). It says what must hold for all inputs in the
  encoded model.
- **Reference-model differentials (`proof/wer06_rounding.json`,
  `proof/wer07_allocate.json`, `proof/wer12_proration.json`,
  `proof/wer14_fx.json`)** exhaust small domains against `weregild.model`,
  which is the executable reference inside this repository.
- **This oracle (`proof/oracle_diff.json`)** is T4 residue: a much smaller
  bounded grid, but evaluated by an implementation outside the repository and
  outside the `pkg/decimal` dependency. It can catch a defect that is common to
  the kernel, the model and the decimal package (for example a wrong rounding
  tie rule or a wrong allocation tie-break); it cannot prove the property. If a
  future change to a kernel or to `pkg/decimal` disagrees with these fixtures,
  regenerate only after confirming which side is correct, and record the
  counterexample before changing a golden.
