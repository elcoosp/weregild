# TLA+ model — payment-processor fees at settlement

`WER-38` covers `reconcile.settle_with_fee`: a payment carries a processor fee of
`fee_bps` basis points of its gross amount, rounded once into the currency's minor unit
with the caller's `decimal.Rounding` mode, and only the net amount (`gross - fee`) is
applied with the WER-34 settlement rules. A rate above 10000 basis points and a payment
whose net is not positive fail `std.Malformed`, and a zero rate settles exactly like
`settle`. This model gives the fee arithmetic, the rejection guards and the single-invoice
settlement bounds an explicit transition-system check against an independent oracle.

`specs/weregild_fee.tla` models `weregild/reconcile.blood`'s `settle_with_fee` over the
fee computation and the WER-34 single-payment settlement core:

- when `fee_bps > 10000` the outcome is a `Malformed` rejection;
- the fee is `round(gross * fee_bps / 10000, mode)` with a single rounding into minor
  units for all seven rounding modes (`HalfEven`, `HalfAwayFromZero`, `HalfTowardZero`,
  `TowardZero`, `AwayFromZero`, `Ceiling`, `Floor`);
- the net is `gross - fee`; when the net is zero or below the outcome is a `Malformed`
  rejection;
- an accepted net settles one invoice with the WER-34 rule: `paid = min(net, invoice)`,
  `outstanding = invoice - paid`, `unapplied = net - paid`;
- at `fee_bps = 0` the fee is zero, the net is the gross and the settlement outcome is
  identical to plain `settle`.

The finite abstraction scans 18 payment amounts (`-1..10000` minor units, including the
1499/10 bps double-rounding witness, the 250/100 bps tie and the negative/zero net
boundary), 17 basis-point rates (`0..12000`), 7 rounding modes and 9 invoice grosses with a
deterministic index counter, so every reachable state is one fee input with its computed
fee, net, acceptance, failure and settlement outcome plus the plain WER-34 outcome for the
zero-rate identity.

The independent oracle never calls the implementation quotient/remainder rounding. It
scans the two integer candidates around `floor(gross * bps / 10000)` (a bounded candidate
window) by multiplication comparisons for the floor/ceiling modes and by distance
comparisons for the half modes, with the tie broken by parity or direction per rounding
mode. `OracleNet(gross, bps, mode) = gross - OracleFee(...)`. The `WrongOracle` mutant
makes the oracle off by one, proving the agreement invariants are not an identity copy.

| File | Role |
| --- | --- |
| `specs/weregild_fee.tla` | model: fee, net, guards, single-payment settlement, oracle and WER-38 invariants |
| `specs/weregild_fee.cfg` | main config: all guards enabled |
| `specs/weregild_fee-mutant-negative-net-accepted.cfg` | mutant: the net > 0 guard is dropped, accepting a negative net — must fail |
| `specs/weregild_fee-mutant-over-10000-bps-accepted.cfg` | mutant: a rate above 10000 bps is accepted and passes through unfee'd — must fail |
| `specs/weregild_fee-mutant-double-rounding.cfg` | mutant: the fee is rounded twice (hundredths, then minor units) — must fail |
| `specs/weregild_fee-mutant-zero-rate-identity-broken.cfg` | mutant: one minor unit is charged at `fee_bps = 0` — must fail |
| `specs/weregild_fee-mutant-fee-added-to-net.cfg` | mutant: `net = gross + fee` instead of `gross - fee` — must fail |
| `specs/weregild_fee-mutant-oracle-non-identity.cfg` | mutant: the oracle is off by one (non-identity) — must fail |
| `specs/weregild_fee-mutant-over-settle.cfg` | mutant: settlement skips the invoice gross cap — must fail |
| `tools/tla_fee.sh` | gate: runs all eight configs, checks expected verdicts, docs, proof JSON and the WER-38 mechanism note |
| `proof/tla_fee.json` | gate record |

## Run

```sh
./tools/tla_fee.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). TLC exits 12 on an invariant violation. It fails on zero work (no configs or
no generated states), requires `INVARIANT Inv` in every config, self-tests both guards,
requires exit 12 on each mutant, and requires `docs/TLA_FEE.md`, `proof/tla_fee.json` and
the `inv.toml` WER-38 mechanism note citing the model and the gate.

## Invariants checked (main config)

- `RateBoundOk`: `fee_bps > 10000` is rejected with `Malformed`.
- `NetPositive`: an accepted outcome has `net > 0`.
- `NetBounds`: an accepted outcome has `0 <= net <= gross`.
- `FeeBounds`: an accepted outcome has `0 <= fee <= gross`.
- `FeeArithmetic`: an accepted outcome has `gross = net + fee`.
- `SingleRounding`: an accepted fee equals the independent single-rounding oracle.
- `OracleAgreement`: an accepted net equals the independent net oracle.
- `NetRefusal`: `fee_bps <= 10000` and `net <= 0` is rejected with `Malformed`.
- `ZeroRateIdentity`: `fee_bps = 0` gives fee 0, `net = gross` and the same settlement
  outcome as plain `settle`.
- `SettlementBounds`: an accepted settlement has `0 <= paid <= min(net, invoice)`,
  `outstanding = invoice - paid` and `unapplied = net - paid`.
- `TypeOk`: finite state domains and bounds.

## Results (2027-01-01, sTLA+ v1.14.0 / TLC 2026.12.16, macOS arm64)

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_fee.cfg` | no error | 19279 / 19278 |
| `weregild_fee-mutant-negative-net-accepted.cfg` | `Inv` violated (initial state, expected) | 1 / 1 |
| `weregild_fee-mutant-over-10000-bps-accepted.cfg` | `Inv` violated (expected) | 344 / 344 |
| `weregild_fee-mutant-double-rounding.cfg` | `Inv` violated (expected) | 653 / 653 |
| `weregild_fee-mutant-zero-rate-identity-broken.cfg` | `Inv` violated (initial state, expected) | 1 / 1 |
| `weregild_fee-mutant-fee-added-to-net.cfg` | `Inv` violated (expected) | 250 / 250 |
| `weregild_fee-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 239 / 239 |
| `weregild_fee-mutant-over-settle.cfg` | `Inv` violated (expected) | 358 / 358 |

No new implementation defect was found; the model confirms `WER-38` and pins six
plausible regressions of the fee path plus one of the settlement cap.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of
  `settle_with_fee` and the single-invoice settlement rule; the real code is still covered
  by `weregild/fee_tests.blood` and the SMT bounds in `proof/smt/wer38_*.smt2`.
- **Bounded domain.** 18 payments, 17 rates, 7 modes and 9 invoices are scanned; the full
  i64 range and the multi-invoice cascade are covered by the implementation tests and the
  WER-34 settlement model.
- **One rounding mode per state.** The oracle checks one mode at a time as parameterized;
  it does not prove the mode dispatch in Blood.
- **The rate cap is also implied by the net guard** for the single-rounding fee (a rate
  above 10000 bps always yields a non-positive net); the model keeps the rate guard as a
  distinct first check and `mutant-over-10000-bps-accepted` tests that the cap is not
  silently bypassed.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified checker.
