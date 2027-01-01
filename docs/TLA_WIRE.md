# TLA+ model — Wire round-trip invariant

`WER-15` is the wire round-trip invariant: `decode(encode(x)) = x` exactly for
`Money`, `LineItem`, `Totals`, `Invoice`, `InvoiceBook`, `CreditNote`,
`CreditLedger`, `UsageEvent` and `AuditEntry`; a document whose currency does
not match the decoder's currency marker fails `WireError.CurrencyMismatch`; a
document with digits beyond the currency's minor unit fails `decimal.Inexact`
and is never rounded. `weregild/wire.blood` implements the fixed-order RFC 8259
documents, and `weregild/wire_model_tests.blood` checks the bounded value grid.
This model gives the round-trip, rejection rules and canonical oracle a finite
state-machine check.

`specs/weregild_wire.tla` models `weregild/wire.blood`:

- nine finite record families with canonical ordered-field wire documents;
- `ImplEncode` builds the canonical document (fixed field order, exact
  minor-unit digit text) and `Decode` parses it back per family;
- `ImplDecode` validates the exact field-name order, the currency marker, the
  status text, the exact amount text, the quantity, the `vat_bps` domain, the
  digest set and the journal keys;
- a document whose currency differs from the marker is refused
  `CurrencyMismatch`; a sub-minor amount text is refused `Inexact`; a wrong or
  missing field is refused `Bad`.

The finite abstraction scans 960 canonical records: currencies `{EUR (2), JPY
(0), KWD (3)}`, minor amounts `{-1, 0, 1, 7}`, texts `{"A","B"}`, quantities
`{"1","2.5","3.50"}`, `vat_bps` `{0, 2000}`, invoice statuses
`{Draft,Issued,Paid,Void}` (credit: `Draft,Issued,Void`), sequence numbers
`0..2`, zero-to-two line selections from two templates, zero-or-one journal
entries, usage ids/metrics/timestamps and two 64-hex audit digests.

The independent canonical oracle never calls the implementation predicates:
`OracleAmtText` holds its own currency amount table, `OracleEncode` builds
canonical documents from its own field builders, and `OracleDecode` recovers
the unique canonical record for a document (restricted to the decoder's
currency marker for currency-bearing families). The `WrongOracle` flag makes
the oracle non-identity so `mutant-oracle-non-identity` shows the oracle is
not an identity copy of the implementation.

| File | Role |
| --- | --- |
| `specs/weregild_wire.tla` | model: nine record families, encoder/decoder, independent canonical oracle, invariants |
| `specs/weregild_wire.cfg` | main config: round-trip identity, currency/sub-minor/wrong-field rejection, oracle agreement |
| `specs/weregild_wire-mutant-dropped-field.cfg` | mutant: encoder drops the last field — must fail |
| `specs/weregild_wire-mutant-wrong-currency-accepted.cfg` | mutant: decoder accepts a mismatched currency — must fail |
| `specs/weregild_wire-mutant-subminor-accepted.cfg` | mutant: decoder accepts sub-minor digits — must fail |
| `specs/weregild_wire-mutant-reordered-fields.cfg` | mutant: encoder swaps the first two fields — must fail |
| `specs/weregild_wire-mutant-asymmetry.cfg` | mutant: decoder perturbs the reconstructed record — must fail |
| `specs/weregild_wire-mutant-oracle-non-identity.cfg` | mutant: independent oracle is non-identity — must fail |
| `tools/tla_wire.sh` | gate: runs all seven configs, checks expected verdicts (TLC exit 12), self-tests the zero-work and missing-INVARIANT guards, and checks docs, proof JSON and the WER-15 mechanism note |
| `proof/tla_wire.json` | gate record |

## Run

```sh
./tools/tla_wire.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override
with `TLC_SH=...`). It fails on zero work (no configs or no generated states),
requires `INVARIANT Inv` in every config, self-tests both guards, requires TLC
exit 12 on each invariant violation, and requires `docs/TLA_WIRE.md`,
`proof/tla_wire.json` and the `inv.toml` WER-15 mechanism note citing the model
and the gate.

## Invariants checked (main config)

- `Roundtrip`: `decode(encode(x)) = x` exactly for every canonical record in
  every family.
- `CurrencyMismatchRejected`: decoding a canonical document under a different
  currency marker fails `CurrencyMismatch` (an empty credit ledger carries no
  currency field and is excluded).
- `SubMinorRejected`: a document whose first amount carries sub-minor digits
  fails `Inexact`, never rounds.
- `WrongFieldRejected`: a document whose first field is renamed fails `Bad`.
- `OracleAgreement`: the implementation decoder and the independent canonical
  oracle agree on success and on the decoded record for every canonical
  document.
- `TypeOk`: finite state domains.

## Results

| Config | Verdict | States generated / distinct |
| --- | --- | --- |
| `weregild_wire.cfg` | no error | 961 / 960 |
| `weregild_wire-mutant-dropped-field.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_wire-mutant-wrong-currency-accepted.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_wire-mutant-subminor-accepted.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_wire-mutant-reordered-fields.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_wire-mutant-asymmetry.cfg` | `Inv` violated (expected) | 1 / 1 |
| `weregild_wire-mutant-oracle-non-identity.cfg` | `Inv` violated (expected) | 1 / 1 |

Run on 2027-01-01 with sTLA+ v1.14.0 / TLC 2026.12.16 on macOS arm64.

## What the model does not prove

- **Not extraction from Blood.** The model is a hand-written abstraction of the
  wire structs and codecs in `weregild/wire.blood`; JSON syntax, string
  escaping, the 4 MiB decode size bound and `std.json` field denial remain
  covered by the Blood tests and the z3 SMT-LIB2 model
  (`proof/smt/wer15_wire_roundtrip.smt2`).
- **Bounded record grid.** Four minor amounts, three currencies, two line
  templates and short sequences; it is a bounded model check, not an unbounded
  proof over all JSON documents.
- **Aging report, reconciliation and settled journal codecs are not modelled.**
  This model covers the nine families named by the WER-15 statement; the other
  wire codecs remain covered by their Blood tests.
- **sTLA+ itself** is a compared translation of Java TLC, not a verified
  checker.
