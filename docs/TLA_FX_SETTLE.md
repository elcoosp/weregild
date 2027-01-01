# TLA+ model — cross-currency settlement

`WER-37` covers cross-currency settlement: `reconcile.settle_converted` converts every payment
through the EUR cross of the FX table with a single rounding into the invoice currency
(`fx.to_target`, `WER-14`), then applies the `WER-34` settlement rules exactly in that
currency's minor units. Both currency codes must be carried by the table (a same-currency
table payment is the identity), and a payment that converts to zero or below or an unknown
currency code fails `std.Malformed`. This model gives the conversion and settlement core a
finite state-machine check against an independent exact FX oracle.

`specs/weregild_fx_settle.tla` models `weregild/fx.blood` and `weregild/reconcile.blood`:

- the finite currency table carries `EUR` (10000), `USD` (10823) and `KWD` (33100) as scaled
  minor units per EUR; `ZZZ` is an unknown code;
- `ImplConvert(amount, src, dst)` converts a payment amount in source minor units through the
  EUR cross, rounding once into target minor units with half-even ties; an unknown source or
  target code fails `std.Malformed`, and a converted amount of zero or below is refused;
- a same-currency table conversion is the identity for a positive payment;
- `Settle` applies the converted payment to an invoice of gross minor units:
  `applied = min(converted, gross)`, `paid = applied`, `outstanding = gross - applied`;
- a refused conversion leaves the invoice untouched (paid 0, outstanding gross).

The finite abstraction scans source currency in `{EUR, USD, KWD, ZZZ}`, target currency in
`{EUR, USD, KWD, ZZZ}`, amounts `{-100, 0, 1, 2, 7, 8, 50, 500, 2337, 10000, 10823, 50000}`
and invoice gross `{1, 100, 5000, 10000, 100000}` (960 states).

The independent exact oracle never calls `ImplRound`: `OracleCandidates` enumerates the two
integers bracketing the exact rational `amount * rate(target) / rate(source)`, `OracleDist`
measures the integer residual and `OracleBest` picks the closest candidate with the even
tie-break. `OracleValue` applies the `WrongOracle` flag, and `OraclePaid` /
`OracleOutstanding` are the independent settlement oracle. `OracleAgreement` and
`SingleRounding` compare the implementation against the oracle, and the
`mutant-oracle-non-identity` config shows the oracle is not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_fx_settle.tla` | model: finite currency table, EUR cross conversion, rounding, settlement |
| `specs/weregild_fx_settle.cfg` | main config: single rounding, identity, refusals, settlement bounds and oracle agreement |
| `specs/weregild_fx_settle-mutant-double-conversion.cfg` | mutant: convert to EUR minor rounded then to target — must fail |
| `specs/weregild_fx_settle-mutant-wrong-cross-order.cfg` | mutant: amount * rate(source) / rate(target) — must fail |
| `specs/weregild_fx_settle-mutant-unknown-accepted.cfg` | mutant: an unknown currency defaults to a rate — must fail |
| `specs/weregild_fx_settle-mutant-rounded-twice.cfg` | mutant: round the converted minor amount a second time — must fail |
| `specs/weregild_fx_settle-mutant-zero-converted-accepted.cfg` | mutant: accept a converted amount of zero or below — must fail |
| `specs/weregild_fx_settle-mutant-identity-broken.cfg` | mutant: same-currency conversion returns amount + 1 — must fail |
| `specs/weregild_fx_settle-mutant-oracle-non-identity.cfg` | mutant: the independent oracle is off by one — must fail |
| `tools/tla_fx_settle.sh` | gate: runs all eight configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-37 mechanism note |
| `proof/tla_fx_settle.json` | gate record |

## Run

```sh
./tools/tla_fx_settle.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work (no configs or no generated states), requires
`INVARIANT Inv` in every config, self-tests both guards, requires TLC exit 12 on each
invariant violation, and requires `docs/TLA_FX_SETTLE.md`, `proof/tla_fx_settle.json` and the
`inv.toml` WER-37 mechanism note citing the model and the gate.

## Invariants checked (main config)

- `SameCurrencyIdentity`: a positive same-currency table payment converts to itself.
- `ConvertedPositive`: a successful conversion is strictly positive.
- `UnknownRejected`: an unknown source or target code fails `std.Malformed` and settles
  nothing.
- `ZeroNegativeRejected`: a payment amount `<= 0` fails `std.Malformed`.
- `RoundedToZeroRejected`: a known pair whose exact converted amount is `<= 0` fails
  `std.Malformed`.
- `SingleRounding`: a successful conversion equals the independent exact oracle.
- `OracleAgreement`: success agrees with the oracle.
- `SettlementConservation`: `paid + outstanding = gross`.
- `PaidBounds`: `0 <= paid <= gross`.
- `AppliedMatches`: `applied = min(converted, gross)`, 0 on refusal.
- `FailedNoSettlement`: a refused conversion leaves the invoice unpaid.
- `SettlementOracleAgreement`: paid/outstanding equal the independent settlement oracle.
- `TypeOk`: finite state domains.

## Results

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_fx_settle.cfg` | no error | 961 / 960 |
| `weregild_fx_settle-mutant-double-conversion.cfg` | `Inv` violated (expected) | 305 / 305 |
| `weregild_fx_settle-mutant-wrong-cross-order.cfg` | `Inv` violated (expected) | 65 / 65 |
| `weregild_fx_settle-mutant-unknown-accepted.cfg` | `Inv` violated (expected) | 183 / 183 |
| `weregild_fx_settle-mutant-rounded-twice.cfg` | `Inv` violated (expected) | 3 / 3 |
| `weregild_fx_settle-mutant-zero-converted-accepted.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_fx_settle-mutant-identity-broken.cfg` | `Inv` violated (expected) | 2 / 2 |
| `weregild_fx_settle-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 63 / 63 |

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of `fx.to_target`
  and `reconcile.settle_converted`; decimal scaling, the real FX table and the Blood
  functions remain covered by `weregild/convert_tests.blood` and `proof/wer37_fx_settle.json`.
- **Bounded currency table and inputs.** Three known currencies plus one unknown code, two
  rounding modes worth of values (half-even only) and a finite amount/gross grid; it is a
  bounded model check, not an unbounded proof over all Decimal inputs.
- **Dated tables not modelled.** `settle_converted_dated`'s date lookup and duplicate-date
  refusals are covered by the Blood tests, not this model.
- **Single payment, single invoice.** The two-invoice cascade and unapplied surplus are
  covered by the `WER-34` settlement model and tests.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
