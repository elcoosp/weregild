# TLA+ model — invoice totals conservation

`WER-01` requires that an invoice's `subtotal` equals the sum of its line nets, its `tax`
equals the sum of its line taxes and its `total` equals the sum of its line grosses and
`subtotal + tax`, exactly in the currency's minor units, with each line net and line tax
rounded once (half-even) and no rounding or drift loss when the totals are assembled. This
model covers `LineItem.net`, `LineItem.tax`, `LineItem.gross` and `Invoice.totals` from
`weregild/invoice.blood` over a finite grid of invoices of 0..3 lines drawn from a small
line grid that includes exact ties, non-exact VAT rates, a zero line, a negative line, the
double-rounding witnesses and a tax-from-exact-net witness. It checks the model against an independent rounding and
totals oracle and pins seven plausible regressions.

`specs/weregild_totals.tla` models `weregild/invoice.blood`'s totals contract:

- `LineItem.net` rounds `unit_price * quantity` once directly (half-even) into minor units;
- line tax rounds `net * vat_bps / 10000` once directly (half-even) into minor units from
  the already rounded line net;
- line gross is `net + tax` exactly, with no further rounding;
- `Invoice.totals` sums the per-line nets and per-line taxes in exact minor units, so
  `subtotal = sum(line net)`, `tax = sum(line tax)`, `total = sum(line gross)` and
  `total = subtotal + tax`; an empty invoice totals zero.

The finite abstraction scans one whole invoice per state with a deterministic index over
every sequence of 0..3 lines drawn from the 13-entry `LineSpecs` grid (1 + 13 + 169 + 2197
= 2380 invoices). All amounts are integers in the currency's minor unit, exactly as the
implementation stores them. The grid includes the empty invoice, a zero line, exact VAT
(`2000`), odd VAT (`4999`, `333`), the net double-rounding witness `1.4999` (1 rounded
once, 2 rounded twice), the tax double-rounding witness `1.4997` (1 rounded once, 2 rounded
twice), exact half-even ties on the net (`2.5`, `0.5`) and on the tax (`1.5`, `2.5`), a
negative line, fractional/large quantities, and the tax-from-exact-net witness `p=12, qty=2,
qs=1, vat=2500` (exact net 2.4 rounds to 2; tax from the rounded net is 0 while tax from the
unrounded exact net is 1, so computing line tax from the exact net violates `Inv`).

The independent oracle never calls the implementation predicates. `OracleRound` scans the
two integer magnitude candidates around `floor(|num|/den)` and selects one by multiplication
bound checks (`Floor`, `Ceiling`) or distance comparisons with an explicit tie rule
(`HalfEven`). `OracleTotals` re-derives the per-line nets, taxes and grosses and the three
invoice totals (`subtotal`, `tax`, `total`) from the oracle alone. The `WrongOracle` mutant
makes the oracle off by one, proving the agreement invariants are not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_totals.tla` | model: line net/tax/gross, invoice totals, independent oracle and WER-01 invariants |
| `specs/weregild_totals.cfg` | main config: no mutants enabled |
| `specs/weregild_totals-mutant-double-rounding.cfg` | mutant: per-line net/tax rounded twice through a finer intermediate scale — must fail |
| `specs/weregild_totals-mutant-total-drops-tax.cfg` | mutant: total is subtotal, dropping the tax sum — must fail |
| `specs/weregild_totals-mutant-subtotal-off-by-one.cfg` | mutant: the subtotal sum is one minor unit high — must fail |
| `specs/weregild_totals-mutant-tax-floor.cfg` | mutant: line tax truncates instead of half-even — must fail |
| `specs/weregild_totals-mutant-line-net-ceil.cfg` | mutant: line net rounds up instead of half-even — must fail |
| `specs/weregild_totals-mutant-tax-from-exact.cfg` | mutant: line tax is computed from the unrounded exact net instead of the rounded line net — must fail |
| `specs/weregild_totals-mutant-oracle-non-identity.cfg` | mutant: the independent oracle is off by one (non-identity) — must fail |
| `tools/tla_totals.sh` | gate: runs all eight configs, checks expected verdicts, docs, proof JSON and the WER-01 mechanism note |
| `proof/tla_totals.json` | gate record |

## Run

```sh
./tools/tla_totals.sh
```

The gate uses the pinned sTLA+ release runner at `tools/tla/tlc.sh` (sTLA+ v1.14.0 /
TLC 2026.12.16). TLC exits 12 on an invariant violation; the gate fails when any config
generates zero states, when any config lacks `INVARIANT Inv`, and self-tests both guards.
