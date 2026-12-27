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
