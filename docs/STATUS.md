# weregild — status

Toolchain Blood 0.0.25. Each phase closes only when `blood check && blood lint && blood test`
are green, the gate binary passes, and the claim rows for the phase are verified.

## Gates

| Gate | Meaning | State |
|---|---|---|
| G0 | no-float: no binary float in library source; exact decimal money | pass (R0) |
| G1 | comptime VAT rules | pending (R1) |
| G2 | invoice lifecycle | pending (R2) |
| G3 | subscription proration | pending (R3) |
| G4 | usage ingestion | pending (R4) |
| G5 | FX + glotte locale formats | pending (R5) |
| G6 | PDF write path | pending (R6) |
| G7 | hash-chained audit | pending (R6) |
| G8 | aorte CLI | pending (R6) |

## Phase log

| Phase | Scope | Doc | State |
|---|---|---|---|
| R0 | `Money<Cur>` decimal, G0 | [R0.md](R0.md) | done |
| R1 | comptime VAT rules | — | in progress |
| R2 | invoice lifecycle | — | in progress |
| R3 | subscription proration | — | in progress |
| R4 | usage ingestion | — | in progress |
| R5 | fx + glotte locale formats | — | in progress |
| R6 | PDF write + audit + aorte CLI | — | in progress |

## Finish gate (run from the repo root)

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood check && blood lint && blood test
blood run weregild.gates.main -- weregild
```
