# TLA+ model — allocation-free hot path

`WER-20` states that the Money hot path is allocation free: `Money.add`, `Money.sub`,
`Money.mul`, `Money.div`, `Money.compare` and `tax_on` perform zero heap allocations.
`weregild/money.blood`, `weregild/tax.blood`, `weregild.bench/budget_tests.blood` and
`weregild/money_edge_tests.blood` mark these entry points with
`@budget(max_heap_allocs: 0)`, and `Money.add` carries a signed-magnitude fast path for
operands already at the currency minor-unit scale. This model gives the allocation
decision and the exact value/rounding decisions a finite state-machine check against an
independent hot-path oracle.

`specs/weregild_alloc_free.tla` scans six operation grids over the three currencies
(`JPY` 0 minor units, `EUR` 2, `KWD` 3) and boundary amounts
`{IntMin, -100, -10, -1, 0, 1, 10, 100, IntMax}`:

- `ImplAdd` models the signed-magnitude fast path: exact sum inside `[IntMin, IntMax]`,
  `std.Overflow` outside it, zero cancellation `a + (-a) = 0` on the same fast path;
- `ImplSub` models checked difference with `std.Overflow` outside the range;
- `ImplMul` / `ImplDiv` model one half-even rounding into minor units over the quantity
  grid `{0, 1, 1/2, 3/2, 5/2, -1}` and the divisor grid `{0, 1, 1/2, 2, 3/2, 5}`; a zero
  divisor fails `std.DivByZero`;
- `ImplCmp` models the ordering `(-1, 0, 1)` in the operand currency;
- `ImplTax` models `tax_on` as `round_half_even(net * bps / 10000)` over the VAT rate
  grid `{0, 550, 1999, 2000, 10000}` bps;
- each result record carries `ok`, `value`, `reason` and the heap allocation count.

TLC integers are signed 32-bit, so the model uses the 16-bit signed boundaries
`IntMin = -32768` and `IntMax = 32767`; the implementation's `i64` bounds are
`-2^63` and `2^63 - 1`. The range decision and boundary shape are identical at either
width, and the Blood tests exercise the literal `i64` grid.

The independent hot-path oracle never calls the implementation predicates:
`OracleMin`/`OracleMax` are computed from `2^15`, `OracleRound` is a separate half-even
magnitude rounding, `OracleAdd`/`Sub`/`Mul`/`Div`/`Cmp`/`Tax` compute `ok`, `value` and
`reason` from their own tables, and `OracleAllocs` returns `0` for the hot path. The
`WrongOracle` flag perturbs the oracle to report one allocation so
`mutant-oracle-non-identity` proves the oracle is not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_alloc_free.tla` | model: six hot-path operations over finite currencies, amounts, quantities, divisors and rates, allocation counts, independent hot-path oracle |
| `specs/weregild_alloc_free.cfg` | main config: zero allocations, exact values and rounding, overflow and DivByZero refusal, zero-rate identity, oracle agreement |
| `specs/weregild_alloc_free-mutant-add-alloc.cfg` | mutant: add allocates on the `a+b = 0` cancellation branch — must fail |
| `specs/weregild_alloc_free-mutant-sub-alloc.cfg` | mutant: sub allocates on the overflow branch — must fail |
| `specs/weregild_alloc_free-mutant-mul-alloc.cfg` | mutant: mul allocates on an exact half tie — must fail |
| `specs/weregild_alloc_free-mutant-div-alloc.cfg` | mutant: div allocates on the zero-divisor branch — must fail |
| `specs/weregild_alloc_free-mutant-cmp-alloc.cfg` | mutant: compare allocates on equal operands — must fail |
| `specs/weregild_alloc_free-mutant-tax-alloc.cfg` | mutant: tax_on allocates on a zero rate — must fail |
| `specs/weregild_alloc_free-mutant-mul-tie-wrong.cfg` | mutant: half ties round away from zero — must fail |
| `specs/weregild_alloc_free-mutant-tax-scale-wrong.cfg` | mutant: tax_on divides by 100 instead of 10000 — must fail |
| `specs/weregild_alloc_free-mutant-divzero-accepted.cfg` | mutant: a zero divisor is accepted — must fail |
| `specs/weregild_alloc_free-mutant-oracle-non-identity.cfg` | mutant: independent oracle reports one allocation — must fail |
| `tools/tla_alloc_free.sh` | gate: runs all eleven configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-20 mechanism note |
| `proof/tla_alloc_free.json` | gate record |

## Run

```sh
./tools/tla_alloc_free.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both guards, requires TLC exit 12 on each
invariant violation, and requires `docs/TLA_ALLOC_FREE.md`, `proof/tla_alloc_free.json`
and the `inv.toml` WER-20 mechanism note citing the model and the gate.

## Invariants checked (main config)

- `ZeroAllocs`: add, sub, mul, div, compare and tax_on each report zero heap allocations.
- `AddExact`: add agrees with the exact sum and the `std.Overflow` decision.
- `SubExact`: sub agrees with the exact difference and the `std.Overflow` decision.
- `MulExact`: mul agrees with half-even rounding of the exact product.
- `DivExact`: div agrees with half-even rounding of the exact quotient.
- `CmpExact`: compare returns `-1`, `0` or `1` by value.
- `TaxExact`: tax_on agrees with half-even `net * bps / 10000`.
- `DivByZeroRefused`: a zero divisor fails `std.DivByZero` with value 0.
- `TaxZeroRate`: a zero bps rate returns exactly zero tax.
- `OracleAgreement`: every result record equals the independent hot-path oracle.
- `TypeOk`: finite state domains.

## Results

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_alloc_free.cfg` | no error | 1189 / 1188 |
| `weregild_alloc_free-mutant-add-alloc.cfg` | `Inv` violated (expected) | 49 / 49 |
| `weregild_alloc_free-mutant-sub-alloc.cfg` | `Inv` violated (expected) | 13 / 13 |
| `weregild_alloc_free-mutant-mul-alloc.cfg` | `Inv` violated (expected) | 550 / 550 |
| `weregild_alloc_free-mutant-div-alloc.cfg` | `Inv` violated (expected) | 487 / 487 |
| `weregild_alloc_free-mutant-cmp-alloc.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_alloc_free-mutant-tax-alloc.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_alloc_free-mutant-mul-tie-wrong.cfg` | `Inv` violated (expected) | 550 / 550 |
| `weregild_alloc_free-mutant-tax-scale-wrong.cfg` | `Inv` violated (expected) | 1081 / 1081 |
| `weregild_alloc_free-mutant-divzero-accepted.cfg` | `Inv` violated (expected) | 487 / 487 |
| `weregild_alloc_free-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 1 / 1 |

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of the hot-path
  allocation and rounding decisions; the Blood `@budget(max_heap_allocs: 0)` tests remain
  the executable record for the literal implementation.
- **Scaled boundary.** TLC's signed 32-bit integers cannot hold the `i64` limits, so the
  model checks a 16-bit boundary abstraction; the literal `i64` boundaries are covered by
  the Blood tests.
- **Allocator semantics.** The model counts heap allocation decisions per op (`0` on the
  fast path, `1` on the mutant branch); it does not model the Blood runtime heap.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
