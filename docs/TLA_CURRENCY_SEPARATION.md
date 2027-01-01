# TLA+ model — currency separation

`WER-03` is the currency-separation invariant: `Money<A>` and `Money<B>` cannot be combined
unless `A = B`, and no arithmetic crosses currencies. The Blood implementation carries the
currency as a type parameter on `Money<C>`, so a cross-currency call is a compile error at the
call site; the `Money` operations (`add`, `sub`, `mul`, `div`, `cmp`) take same-currency
handles and there is no conversion on the Money surface. This model gives that contract a
finite state-machine check against an independent currency-type oracle.

`specs/weregild_currency_separation.tla` models `weregild/money.blood` and
`weregild/currency.blood`:

- a typed handle records `(cur, minor)`: its currency type and its minor-unit amount;
- `ImplOp(op, cA, a, cB, b)` runs one of `add`, `sub`, `mul`, `div` or `compare` over two
  handles; it accepts only when `cA = cB`, returns a result carrying the operand currency,
  and refuses a currency mismatch with reason `TypeMismatch` and no result amount;
- `mul` and `div` keep the operand currency; `compare` returns the ordering value;
- there is no explicit conversion on the Money surface, and no operation silently converts a
  mismatched operand.

The finite abstraction scans both currencies in `{USD, EUR, JPY}`, both minor amounts in
`{1, 2, 3, 5}`, and the operation in `{add, sub, mul, div, compare}` (720 inputs).

The independent currency-type oracle never calls the implementation predicates:
`OracleTypesMatch` decides whether two handles share a type, `OracleValue` holds its own
value-operation table, and `OracleOp` computes the exact acceptance, result type and result
amount. The `WrongOracle` flag perturbs the oracle amount so `mutant-oracle-non-identity`
shows the oracle is not an identity copy of the implementation.

| File | Role |
| --- | --- |
| `specs/weregild_currency_separation.tla` | model: typed handles, add/sub/mul/div/compare, independent currency-type oracle |
| `specs/weregild_currency_separation.cfg` | main config: same-currency validity, cross-currency refusal, result type, no conversion, oracle agreement |
| `specs/weregild_currency_separation-mutant-cross-currency-add-accepted.cfg` | mutant: a cross-currency add is accepted — must fail |
| `specs/weregild_currency_separation-mutant-sub-accepts-mismatch.cfg` | mutant: a cross-currency sub is accepted — must fail |
| `specs/weregild_currency_separation-mutant-compare-mismatch-accepted.cfg` | mutant: a cross-currency compare is accepted — must fail |
| `specs/weregild_currency_separation-mutant-result-wrong-currency.cfg` | mutant: an accepted result carries USD instead of the operand currency — must fail |
| `specs/weregild_currency_separation-mutant-conversion-accepted.cfg` | mutant: a cross-currency operation silently converts its operand and is accepted — must fail |
| `specs/weregild_currency_separation-mutant-oracle-non-identity.cfg` | mutant: the independent oracle amount is off by one — must fail |
| `tools/tla_currency_separation.sh` | gate: runs all seven configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-03 mechanism note |
| `proof/tla_currency_separation.json` | gate record |

## Run

```sh
./tools/tla_currency_separation.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both guards, requires TLC exit 12 on each
invariant violation, and requires `docs/TLA_CURRENCY_SEPARATION.md`,
`proof/tla_currency_separation.json` and the `inv.toml` WER-03 mechanism note citing the
model and the gate.

## Invariants checked (main config)

- `SameCurrencyOpValid`: a same-currency operation is accepted with reason `None`.
- `CrossCurrencyOpRefused`: every different-currency add, sub, mul, div and compare is
  refused typed with reason `TypeMismatch` and produces no amount.
- `CompareMismatchRefused`: a cross-currency compare is refused.
- `ResultTypeEqualsOperand`: an accepted result carries the operand currency type.
- `NoExplicitConversion`: an accepted operation never crosses currency types (no conversion
  smuggled into the Money surface).
- `SameCurrencyValueExact`: a same-currency result is exact in minor units and keeps the
  operand currency.
- `OracleAgreement`: acceptance, result type and result amount agree with the independent
  currency-type oracle.
- `TypeOk`: finite state domains.

## Results

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_currency_separation.cfg` | no error | 721 / 720 |
| `weregild_currency_separation-mutant-cross-currency-add-accepted.cfg` | `Inv` violated (expected) | 2 / 2 |
| `weregild_currency_separation-mutant-sub-accepts-mismatch.cfg` | `Inv` violated (expected) | 146 / 146 |
| `weregild_currency_separation-mutant-compare-mismatch-accepted.cfg` | `Inv` violated (expected) | 578 / 578 |
| `weregild_currency_separation-mutant-result-wrong-currency.cfg` | `Inv` violated (expected) | 14 / 14 |
| `weregild_currency_separation-mutant-conversion-accepted.cfg` | `Inv` violated (expected) | 2 / 2 |
| `weregild_currency_separation-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 1 / 1 |

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of the
  `Money<C>` type parameter and the `Money` operations; the compiler's type checking and the
  Blood `Money` functions remain covered by the Blood tests.
- **Bounded currency table and inputs.** Three currencies, four positive minor amounts and
  five operations; it is a bounded model check, not an unbounded proof over all Money values.
- **Overflow and scale not modelled.** `std.Overflow`, rounding and the minor-unit scale are
  covered by `docs/TLA_MONEY_SCALE.md`, `docs/TLA_OVERFLOW.md` and the Blood tests.
- **FX module out of scope.** Cross-currency conversion in `weregild/fx.blood` is a separate
  API of its own type, not part of the `Money` arithmetic surface; `docs/TLA_FX_SETTLE.md`
  models it.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
