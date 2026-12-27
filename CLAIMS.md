# weregild — claims ledger

Every claim is machine-checkable from a test, a golden, or a gate binary. A claim is only
marked **verified** when the named artifact passes in the finish gate.

| ID | Phase | Claim | Verified by |
|---|---|---|---|
| C0-1 | R0 | `Money<C>` stores an exact `decimal.Decimal` at the currency's minor-unit scale; no binary float type appears in the library source. | `weregild/money_tests.blood` + `weregild.gates` G0 scan |
| C0-2 | R0 | Currencies are compile-time distinct: `Money<EUR>` and `Money<USD>` cannot be added; only same-currency ops typecheck. | `weregild/money_tests.blood` |
| C0-3 | R0 | `allocate` is penny-exact: shares always sum to the total for arbitrary weights (largest remainder). | `weregild/money_tests.blood` |
| C0-4 | R0 | Parsing refuses sub-minor digits instead of rounding (`decimal.Inexact`); construction rounds only when an explicit `Rounding` is passed. | `weregild/money_tests.blood` |
| C0-5 | R0 | Additive and multiplicative overflow fail `std.Overflow`; no value wraps or saturates. | `weregild/money_tests.blood` |
