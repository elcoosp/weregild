---
project: weregild
version: 0.1.0
status: commissioned
blood: v0.0.29
license: MIT OR Apache-2.0
repo: elcoosp/weregild
role: billing / invoicing (the blood-price)
agent_days_total: 60
phases: [R0, R1, R2, R3, R4, R5, R6]
gates: [G0, G1, G2, G3, G4, G5, G6, G7, G8]
---

# weregild — billing / invoicing (the blood-price)

## 0. Thesis

Zero billing library in the ecosystem. `weregild` is the old "blood-price" → the invoice.

## 1. Juice

- Stripe: idempotency keys, typed money, proration.
- Kill Bill: invoice lifecycle, subscriptions.
- Lago: usage-based billing, event ingestion.
- Invoice Ninja: PDF templates.
- Go money / `pkg/decimal`: no float.
- EU VAT OSS / reverse-charge.
- ECB FX rates.

## 2. Architecture

```
weregild/
  money/         # Money<Cur> over pkg/decimal (never f64)
  tax/           # comptime VAT rules
  invoice/       # typed invoice lifecycle
  credit/        # credit notes + credit ledger (over-credit bound)
  einvoice/      # UBL 2.1 / EN 16931 invoice XML export
  subscription/  # proration
  usage/         # event ingestion
  fx/            # ECB rates
  pdf/           # PDF 1.7 writer (pkg/pdf validates in tests)
  audit/         # hash chain
  cli/           # aorte
```

## 3. 10x

- `Money<Cur>` typed (`pkg/decimal`, **never a float**).
- Comptime VAT rules.
- Idempotency by construction.
- Hash-chained audit trail.
- Locale formats via **glotte**, diagnostics via **thrombin**.
- PDF export via a from-scratch PDF 1.7 writer (`weregild.pdf`; `pkg/pdf` is the test validator).

## 4. Roadmap (60 days, ≈3 months)

| Phase | Content | d | Gate |
|---|---|---|---|
| R0 | Money<Cur> decimal | 8 | G0 no-float |
| R1 | comptime VAT rules | 10 | G1 |
| R2 | invoice lifecycle | 10 | G2 |
| R3 | subscription proration | 8 | G3 |
| R4 | usage ingestion | 8 | G4 |
| R5 | fx + glotte locale formats | 6 | G5 |
| R6 | PDF write + audit + aorte CLI | 10 | G6–G8 |

## 5. Wiring

`pkg/decimal`/`rational`, `pkg/pdf` (write), **glotte**, **thrombin**, **veilleur**, **charnel**
(signing keys), `aorte`, `thorn`.

## 6. Non-goals

Not a PSP (no card processing) — billing and invoicing only.

## 7. Proof-first delta (2026-12-28)

weregild adopts the proof-first doctrine (`~/.capy/drive/captain-bloody/specs/proof-first-doctrine.md`).
The library is now defined by `inv.toml`: every invariant has a declared tier (T0 construction /
compiler theorem, T1 contracts, T2 bounded exhaustive / FSM model-check, T3 kernel or algebraic
lemma, T4 justified residue) and a target tier, and the tier ratchet only lowers.

- **Spec first**: `SPEC.md` is frozen semantics; `weregild.model` is the slow, pure, empty-`needs`
  executable reference; `PROOF_HOLES.md` lists every dependency assumption.
- **R0 (revised)**: SPEC + reference model + `inv.toml` + `PROOF_HOLES.md`; G0 = spec frozen,
  model runs, every public API has at least one invariant.
- **Phase gates**: keyed on INV-ids and artifact hashes under `proof/`, never on activity.
  T4 residue (fuzz, corpora, external oracles such as pkg/pdf) is justified per entry.
- **Final phase**: tier-lowering sweep — T2 artifacts for conservation, rounding, allocation,
  proration, FX, lifecycle, idempotency, audit chain, wire round-trip, PDF well-formedness;
  T0/T1 where construction or contracts can carry the property; the residue shrinks.
- **Reference model as oracle**: fast kernels are validated against `weregild.model` by
  exhaustive small-domain differentials (translation validation), not by external expectations.
