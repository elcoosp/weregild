# weregild — status

Toolchain Blood 0.0.25. Each phase closes only when `blood check && blood lint && blood test`
are green, the gate binary passes, and the claim rows for the phase are verified.

## Gates

| Gate | Meaning | State |
|---|---|---|
| G0 | no-float: no binary float in library source; exact decimal money | pass |
| G1 | comptime VAT rules | pass |
| G2 | invoice lifecycle + idempotency | pass |
| G3 | subscription proration | pass |
| G4 | usage ingestion | pass |
| G5 | FX + glotte locale formats | pass |
| G6 | PDF write path | pass |
| G7 | hash-chained audit | pass |
| G8 | aorte CLI | pass |

## Test totals

`blood test`: 119 passed, 0 failed. `blood lint`: 0 findings. `blood check`: ok (5 members).

## Phase log

| Phase | Scope | Doc | State |
|---|---|---|---|
| R0 | `Money<Cur>` decimal, G0 | [R0.md](R0.md) | done |
| R1 | comptime VAT rules, G1 | [phases/R1.md](phases/R1.md) | done |
| R2 | invoice lifecycle, G2 | [phases/R2.md](phases/R2.md) | done |
| R3 | subscription proration, G3 | [phases/R3.md](phases/R3.md) | done |
| R4 | usage ingestion, G4 | [phases/R4.md](phases/R4.md) | done |
| R5 | fx + glotte locale formats, G5 | [phases/R5.md](phases/R5.md) | done |
| R6 | PDF write + audit + aorte CLI, G6–G8 | [phases/R6.md](phases/R6.md) | done |

## Finish gate (run from the repo root)

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood check && blood lint && blood test
blood run weregild.gates.main -- weregild
blood bench weregild.bench
```

## Proof-first registry (inv.toml)

`inv.toml` holds 19 invariants: T0: 4, T2: 15 (enforced: 4, modeled: 15).
Artifacts live under `proof/` with sha256 hashes stamped in the registry. Full semantics in `SPEC.md`,
reference model in `weregild.model`, dependency assumptions in `PROOF_HOLES.md`, trap audit in `docs/TRAP_AUDIT.md`.

| INV | Tier | Target | Status | Artifact |
|---|---|---|---|---|
| WER-01 | T2 | T3 | modeled | `proof/wer01_conservation.json` |
| WER-02 | T2 | T0 | modeled | `proof/wer02_idempotency.json` |
| WER-03 | T0 | T0 | enforced | — |
| WER-04 | T2 | T0 | modeled | `proof/wer04_lifecycle.json` |
| WER-05 | T2 | T3 | modeled | `proof/wer05_audit_chain.json` |
| WER-06 | T2 | T3 | modeled | `proof/wer06_rounding.json` |
| WER-07 | T2 | T3 | modeled | `proof/wer07_allocate.json` |
| WER-08 | T2 | T0 | modeled | `proof/wer08_parse.json` |
| WER-09 | T0 | T0 | enforced | — |
| WER-10 | T0 | T0 | enforced | — |
| WER-11 | T2 | T1 | modeled | `proof/wer11_vat.json` |
| WER-12 | T2 | T3 | modeled | `proof/wer12_proration.json` |
| WER-13 | T2 | T0 | modeled | `proof/wer13_usage.json` |
| WER-14 | T2 | T1 | modeled | `proof/wer14_fx.json` |
| WER-15 | T2 | T1 | modeled | `proof/wer15_wire.json` |
| WER-16 | T2 | T2 | modeled | `proof/wer16_pdf.json` |
| WER-17 | T2 | T0 | modeled | `proof/wer17_trap_audit.json` |
| WER-18 | T0 | T0 | enforced | — |
| WER-19 | T2 | T1 | modeled | `proof/wer19_billing.json` |
