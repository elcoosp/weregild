# weregild

`weregild` — billing / invoicing (the blood-price) — for the Blood language (toolchain 0.0.25).

**Status:** R0–R6 implemented, production-hardened over 12 waves; all gates G0–G8, G-INV, G-API, G-SMT, G-TRAP green (~500 tests; see docs/STATUS.md). The design contract is
[ARCHITECTURE.md](ARCHITECTURE.md); per-phase ledgers are in [docs/STATUS.md](docs/STATUS.md)
[CLAIMS.md](CLAIMS.md), and the invariant registry [inv.toml](inv.toml) (proof-first: SPEC.md, reference model `weregild.model`, PROOF_HOLES.md).

## Modules

| Module | Package | What it does |
|---|---|---|
| `weregild.currency` | `weregild` (pure, `caps: []`) | `Currency` trait + 27 ISO 4217 marker types |
| `weregild.money` | `weregild` | `Money<C>` over `pkg/decimal` — never a float; minor-unit invariant; penny-exact `allocate` |
| `weregild.vat` / `weregild.tax` | `weregild` | compile-time EU-27 VAT table, categories, treatments, OSS destination rule, exact tax arithmetic |
| `weregild.invoice` | `weregild` | typed invoice lifecycle state machine, totals, idempotent `InvoiceBook`, sequential numbering |
| `weregild.subscription` / `weregild.proration` | `weregild` | plans, cycles, exact day-based proration, mid-cycle plan changes, cancellation |
| `weregild.usage` | `weregild` | idempotent event ingestion, windowed totals, graduated / volume tier rating |
| `weregild.fx` / `weregild.format` | `weregild` | ECB-style reference table, single-rounding EUR cross conversion, glotte locale formatting |
| `weregild.audit` | `weregild` | hash-chained audit trail over `pkg/merkle` (SHA-256), roots and inclusion proofs |
| `weregild.pdf` | `weregild.pdf` (pure) | minimal PDF 1.7 writer: text pages and invoice documents, verified through `pkg/pdf` |
| `weregild.gates` | `weregild.gates` | G0 no-float token scanner (gate binary) |
| `weregild.cli` | `weregild.cli` | aorte CLI: `version`, `tax`, `fx`, `invoice` |
| `weregild.wire` | `weregild` | validated JSON wire codecs (money, lines, invoices, events, audit entries) |
| `weregild.model` | `weregild.model` (pure) | slow integer executable reference model; exhaustive differential oracle |
| `weregild.billing` | `weregild.billing` (pure) | end-to-end billing run: invoice + audit + PDF |
| `weregild.store` | `weregild.store` (caps .Fs) | atomic file persistence for invoices, events, audit chain |
| benchmarks | `weregild.bench` | money/tax/invoice/usage/audit/fx/pdf microbenchmarks |

Dependencies are pinned: `decimal` and `merkle` and `pdf` from the Blood 0.0.25 std packages,
`glotte` (`elcoosp/glotte` v0.4.0) and `aorte` (`elcoosp/aorte` v0.1.1) by GitHub tag.

## Workspace layout

```
workspace.blood       workspace manifest (Blood toolchain 0.0.25, 5 members)
weregild/             pure library package (caps: [])
weregild.pdf/         PDF write path package (caps: [])
weregild.cli/         aorte command edge (caps: [.Env, .Fs, .Process, .Stdio, .Tty])
weregild.gates/       G0 no-float gate binary
weregild.bench/       benchmark member
bench/ledger.jsonl    benchmark ledger
docs/                 status, per-phase ledgers, API/GOLDENS/SECURITY/ERRORS/PERF/FUZZING/TRAP_AUDIT/STORE/SMT_PROOFS/RELEASE
proof/                invariant artifacts, z3 SMT proofs, tier audit, INV map
```

## Build and gate

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood check && blood lint && blood test
blood run weregild.gates.main -- weregild
blood run weregild.gates.main -- --inv-map weregild weregild.model weregild.pdf weregild.cli weregild.billing weregild.store weregild.fuzz weregild.bench weregild.gates
blood run weregild.gates.main -- --api-coverage weregild
blood run weregild.gates.main -- --trap-audit
sh proof/smt/run.sh
blood bench weregild.bench
blood build weregild.cli.main -o /tmp/weregild
/tmp/weregild tax 100.00 FR standard
/tmp/weregild fx 100.00 EUR USD
/tmp/weregild invoice --out invoice.pdf
```

License: MIT OR Apache-2.0.
