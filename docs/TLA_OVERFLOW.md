# TLA+ model — Money overflow contract

`WER-09` is the Money overflow contract: every arithmetic overflow on Money fails
`std.Overflow`, with no wrap and no saturation. `SPEC.md` states that any overflow is
`std.Overflow` and no value wraps or saturates; `weregild/money.blood` delegates checked
arithmetic to checked decimal operations wrapped in a declared `std.Overflow`. This model
gives the range decision and the four operations a finite state-machine check against an
independent checked-arithmetic oracle.

`specs/weregild_overflow.tla` models add, subtraction, multiplication and division on a signed
integers near the range boundaries:

- `add(a, b) = a + b`, `sub(a, b) = a - b`, `mul(a, k) = a * k` for integer factors
  `k in {-2, -1, 0, 1, 2}`, and `div(a, d) = trunc(a / d)` for divisors
  `d in {-1, 1, 2}` (division by zero is a separate `std.DivByZero` contract);
- any operation whose exact result is outside `[IntMin, IntMax]` must fail `std.Overflow`
  and return no value;
- every in-range result must be returned exactly, with the correct sign.

TLC integers are signed 32-bit, so the model uses the 16-bit signed boundaries
`IntMin = -32768` and `IntMax = 32767`; the implementation's `i64` bounds are
`-2^63` and `2^63 - 1`. The range decision and boundary shape are identical at either width,
and the Blood tests exercise the literal `i64` and 96-bit Decimal boundaries.

The finite input grid scans `a` and `b` in
`{IntMin, IntMin+1, -10, -1, 0, 1, 10, IntMax-1, IntMax}`, factors `k in {-2, -1, 0, 1, 2}`
and divisors `d in {-1, 1, 2}` (1215 distinct states).

The independent checked-arithmetic oracle never calls the implementation predicates:
`OracleMin`/`OracleMax` are computed from `2^15` rather than the implementation literals,
`OracleInRange` is a separate range predicate, and `OracleAdd`/`OracleSub`/`OracleMul`/
`OracleDiv` compute the exact result and the oracle's own Overflow decision. The
`WrongOracle` flag perturbs the expected in-range value so `mutant-oracle-non-identity` shows
the oracle is not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_overflow.tla` | model: finite boundary amounts, add/sub/mul/div, independent checked-arithmetic oracle |
| `specs/weregild_overflow.cfg` | main config: out-of-range refusal, in-range exactness, oracle agreement |
| `specs/weregild_overflow-mutant-add-wraps.cfg` | mutant: add wraps and accepts — must fail |
| `specs/weregild_overflow-mutant-sub-underflow.cfg` | mutant: sub underflows and accepts — must fail |
| `specs/weregild_overflow-mutant-mul-saturates.cfg` | mutant: mul saturates and accepts — must fail |
| `specs/weregild_overflow-mutant-boundary-off-by-one.cfg` | mutant: range check accepts one past each bound — must fail |
| `specs/weregild_overflow-mutant-sign-flip.cfg` | mutant: negative in-range results flip sign — must fail |
| `specs/weregild_overflow-mutant-oracle-non-identity.cfg` | mutant: independent oracle off by one — must fail |
| `tools/tla_overflow.sh` | gate: runs all seven configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-09 mechanism note |
| `proof/tla_overflow.json` | gate record |

## Run

```sh
./tools/tla_overflow.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both guards, requires TLC exit 12 on each
invariant violation, and requires `docs/TLA_OVERFLOW.md`, `proof/tla_overflow.json` and the
`inv.toml` WER-09 mechanism note citing the model and the gate.

## Invariants checked (main config)

- `AddOverflowRefused` / `SubOverflowRefused` / `MulOverflowRefused` / `DivOverflowRefused`:
  an exact result outside `[IntMin, IntMax]` fails `std.Overflow` with no value.
- `AddExact` / `SubExact` / `MulExact` / `DivExact`: an in-range exact result is returned
  exactly, so nothing wraps, saturates or flips sign.
- `AddOracleAgreement` / `SubOracleAgreement` / `MulOracleAgreement` / `DivOracleAgreement`:
  the implementation verdict and value agree with the independent checked-arithmetic oracle.
- `TypeOk`: finite state domains.

## Results

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_overflow.cfg` | no error | 1216 / 1215 |
| `weregild_overflow-mutant-add-wraps.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_overflow-mutant-sub-underflow.cfg` | `Inv` violated (expected) | 5 / 5 |
| `weregild_overflow-mutant-mul-saturates.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_overflow-mutant-boundary-off-by-one.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_overflow-mutant-sign-flip.cfg` | `Inv` violated (expected) | 5 / 5 |
| `weregild_overflow-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 1 / 1 |

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of the Money range
  decision and add/sub/mul/div; checked decimal arithmetic, the full 96-bit mantissa and the
  Blood functions remain covered by `weregild/money_edge_tests.blood` and
  `weregild/adversarial_edge_tests.blood`.
- **Scaled boundary.** TLC's signed 32-bit integers cannot hold the `i64` limits, so the model
  checks a 16-bit boundary abstraction; the literal `i64` and 96-bit Decimal boundaries are
  covered by the Blood tests.
- **Rounding and division by zero not modelled.** `Money.mul`/`Money.div` rounding is WER-06
  (`docs/TLA_MONEY_SCALE.md`), and division by zero is `std.DivByZero` (WER-17).
- **Allocation and sum not modelled.** Their exactness and conservation are checked by other
  TLA+ models (`docs/TLA_ALLOCATION.md`) and the Blood tests.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
