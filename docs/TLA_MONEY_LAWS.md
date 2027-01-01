# TLA+ model — Money addition laws

`WER-27` states that Money addition is commutative and associative on the bounded
domain (`a+b = b+a`, `(a+b)+c = a+(b+c)`). `SPEC.md` and `weregild/money.blood` also
make addition checked and same-currency: a sum outside the signed minor-unit range
fails `std.Overflow` and a cross-currency add fails `std.Malformed`. This model gives
the addition laws and the boundary behaviour a finite state-machine check against an
independent exact-addition oracle.

`specs/weregild_money_laws.tla` scans every combination of three currencies
(`JPY` 0 minor units, `EUR` 2, `KWD` 3) and three amounts in
`{IntMin, IntMin+1, -10, -1, 0, 1, 10, IntMax-1, IntMax}`:

- `ImplAdd` models same-currency checked minor-unit addition: exact inside
  `[IntMin, IntMax]`, `std.Overflow` outside it, `std.Malformed` across currencies;
- `ImplZero` is the additive identity of the currency;
- the result record carries `ok`, `value`, `cur` and `reason`.

TLC integers are signed 32-bit, so the model uses the 16-bit signed boundaries
`IntMin = -32768` and `IntMax = 32767`; the implementation's `i64` bounds are
`-2^63` and `2^63 - 1`. The range decision and boundary shape are identical at either
width, and the Blood tests exercise the literal `i64` grid.

The independent exact-addition oracle never calls the implementation predicates:
`OracleMin`/`OracleMax` are computed from `2^15` rather than from the implementation
literals, `OracleInRange` is a separate range predicate, `OracleAdd` computes the
exact sum and its own Overflow/Malformed decision, and `OracleZero` is the oracle's
own identity. The `OracleWrong` flag perturbs the expected in-range value so
`mutant-oracle-non-identity` shows the oracle is not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_money_laws.tla` | model: finite currencies and boundary amounts, checked add, independent exact-addition oracle |
| `specs/weregild_money_laws.cfg` | main config: commutativity, associativity, identity, overflow refusal, exactness, currency-mismatch refusal, oracle agreement |
| `specs/weregild_money_laws-mutant-comm-fails.cfg` | mutant: addition depends on operand order — must fail |
| `specs/weregild_money_laws-mutant-assoc-fails.cfg` | mutant: addition is not associative — must fail |
| `specs/weregild_money_laws-mutant-wrap-accepted.cfg` | mutant: out-of-range add wraps and is accepted — must fail |
| `specs/weregild_money_laws-mutant-wrong-zero.cfg` | mutant: zero is 1 instead of 0 — must fail |
| `specs/weregild_money_laws-mutant-boundary-off-by-one.cfg` | mutant: range check accepts one past each bound — must fail |
| `specs/weregild_money_laws-mutant-oracle-non-identity.cfg` | mutant: independent oracle off by one — must fail |
| `specs/weregild_money_laws-mutant-currency-mismatch-accepted.cfg` | mutant: cross-currency add is accepted — must fail |
| `tools/tla_money_laws.sh` | gate: runs all eight configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-27 mechanism note |
| `proof/tla_money_laws.json` | gate record |

## Run

```sh
./tools/tla_money_laws.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both guards, requires TLC exit 12 on each
invariant violation, and requires `docs/TLA_MONEY_LAWS.md`, `proof/tla_money_laws.json`
and the `inv.toml` WER-27 mechanism note citing the model and the gate.

## Invariants checked (main config)

- `Commutative`: `a+b` and `b+a` have the same verdict, value and result currency.
- `Associative`: when both `(a+b)+c` and `a+(b+c)` are defined they agree in value
  and currency (either side may be undefined when an intermediate sum overflows).
- `Identity`: `zero` is the oracle identity, and `zero+a = a = a+zero` in the
  operand's currency.
- `OverflowRefused`: an exact same-currency sum outside `[IntMin, IntMax]` fails
  `std.Overflow` with value 0.
- `Exact`: an in-range same-currency sum is returned exactly in the operand currency.
- `CurrencyMismatchRefused`: a cross-currency add fails `std.Malformed`.
- `OracleAgreement`: every add result equals the independent exact-addition oracle.
- `TypeOk`: finite state domains.

## Results

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_money_laws.cfg` | no error | 19684 / 19683 |
| `weregild_money_laws-mutant-comm-fails.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_money_laws-mutant-assoc-fails.cfg` | `Inv` violated (expected) | 16 / 16 |
| `weregild_money_laws-mutant-wrap-accepted.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_money_laws-mutant-wrong-zero.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_money_laws-mutant-boundary-off-by-one.cfg` | `Inv` violated (expected) | 10 / 10 |
| `weregild_money_laws-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 13 / 13 |
| `weregild_money_laws-mutant-currency-mismatch-accepted.cfg` | `Inv` violated (expected) | 2 / 2 |

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of Money.add;
  the Blood functions and the `i64` grid remain covered by
  `weregild.model/model_tests.blood` (WER-27 differential) and
  `weregild/money_edge_tests.blood`.
- **Scaled boundary.** TLC's signed 32-bit integers cannot hold the `i64` limits, so
  the model checks a 16-bit boundary abstraction; the literal `i64` boundaries are
  covered by the Blood tests and the SMT-LIB2 proof
  (`proof/smt/wer27_add_algebra.smt2`).
- **Subtraction, multiplication and rounding not modelled.** Those are covered by
  `docs/TLA_OVERFLOW.md` and `docs/TLA_MONEY_SCALE.md`.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
