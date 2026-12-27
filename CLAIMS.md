# weregild — claims ledger

Every claim is machine-checkable from a test, a golden, or a gate binary. A claim is only
**verified** when the named artifact passes in the finish gate. Per-phase detail (full claim
text and test names) lives in `docs/phases/R<n>.md`.

## Baseline (R0)

| ID | Claim | Verified by |
|---|---|---|
| C0-1 | `Money<C>` stores an exact `decimal.Decimal` at the currency's minor-unit scale; no binary float type appears in the library source. | `weregild/money_tests.blood` + `weregild.gates` G0 scan |
| C0-2 | Currencies are compile-time distinct: `Money<EUR>` and `Money<USD>` cannot be mixed; only same-currency ops typecheck. | `weregild/money.blood` type design (`Money<C: Currency>`) |
| C0-3 | `allocate` is penny-exact: shares always sum to the total for arbitrary weights (largest remainder). | `weregild/money_tests.blood` |
| C0-4 | Parsing refuses sub-minor digits instead of rounding (`decimal.Inexact`); construction rounds only with an explicit `Rounding`. | `weregild/money_tests.blood` |
| C0-5 | Additive and multiplicative overflow fail `std.Overflow`; no value wraps or saturates. | `weregild/money_tests.blood` |

## R1 — comptime VAT rules (G1): see `docs/phases/R1.md`

C1-1 EU-27 compile-time VAT table · C1-2 categories, treatments, destination/OSS rule ·
C1-3 exact `tax_on` single rounding · C1-4 exact `tax_from_gross`, `gross == net + tax` ·
C1-5 `breakdown` · C1-6 `apply` reverse charge/export/exempt zero tax with tag ·
C1-7 mixed-line invoice sums exactly. Tests: `weregild/tax_tests.blood` (19).

## R2 — invoice lifecycle (G2): see `docs/phases/R2.md`

C2-1 line net/tax/gross single rounding · C2-2 penny-exact multi-rate totals ·
C2-3 totals recomputed, no drift · C2-4..C2-7 total state machine with typed errors ·
C2-8 idempotency by construction (replay touches nothing) · C2-9 refused command records no
key · C2-10..C2-12 sequential numbering, journal, outcome helpers.
Tests: `weregild/invoice_tests.blood` (24).

## R3 — subscription proration (G3): see `docs/phases/R3.md`

C3-1..C3-17: half-open cycles, single-rounding proration over 28/30/31/365/366-day periods,
half-even / half-away ties, complementary halves within one minor unit, penny-exact
allocation, `change_plan` credit/charge/net exactness, `cancel_at`, trial activation,
JPY/KWD minor units. Tests: `weregild/subscription_tests.blood` (17).

## R4 — usage ingestion (G4): see `docs/phases/R4.md`

C4-1..C4-10: typed malformed-event refusal, idempotent ingest by event id, conflict on
payload mismatch, deterministic ordering, exact half-open window totals, graduated tier
rating exact to the cent, volume pricing, empty ledger, rollup. Tests:
`weregild/usage_tests.blood` (17).

## R5 — FX + glotte locale formats (G5): see `docs/phases/R5.md`

C5-1..C5-7: ECB-style compile-time rate table (14 currencies, dated), single-rounding EUR
cross-rate conversion, exact EUR identity, inverse round trip within one minor unit,
`Malformed` on absent marker, glotte currency formatting goldens (en/fr/ru/ja), unknown
locale fallback. Tests: `weregild/fx_tests.blood` (13).

## R6 — PDF write path, audit chain, aorte CLI (G6–G8): see `docs/phases/R6.md`

C6-1..C6-3: hash-chained audit via `pkg/merkle` SHA-256, tamper detection (payload, seq,
hash, dropped entry), Merkle root + inclusion proofs, deterministic hex.
C6-4..C6-5: from-scratch PDF 1.7 writer round-tripping through `pkg/pdf` parse/validate with
extracted text, escaping, determinism.
C6-6..C6-7: aorte CLI (`version`, `tax`, `fx`, `invoice`) wired to the pure library.
Tests: `weregild/audit_tests.blood` (10), `weregild.pdf/pdf_tests.blood` (7) + CLI build.
