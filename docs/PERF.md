# weregild — performance baseline and SLO budgets

Toolchain: Blood `0.0.25`. Machine: Mac mini (arm64, `aarch64-apple-darwin`).
Baseline date: 2026-12-28. Baseline file: `bench/baseline.json` (saved with `--save`).

## Commands

```sh
export PATH="$HOME/.blood/bin:$PATH"

# record the baseline (8 samples, 50 ms warmup, 50 ms minimum per sample)
blood --db /tmp/wg-P5-db bench weregild.bench \
  --samples 8 --warmup-ms 50 --min-ms 50 --save bench/baseline.json

# compare against it (same sampling flags; see the caveat below)
blood --db /tmp/wg-P5-db bench weregild.bench \
  --samples 8 --warmup-ms 50 --min-ms 50 --compare bench/baseline.json

# static profile of the two hottest benchmarks
blood --db /tmp/wg-P5-db profile weregild.bench.bench_pdf_render_invoice --static
blood --db /tmp/wg-P5-db profile weregild.bench.bench_money_add --static
```

`--save` accepts a path; it writes the JSON baseline to `bench/baseline.json` directly
(`saved baseline: bench/baseline.json`). No copy step is needed.

## Baseline numbers

| Benchmark | median ns/iter | p95 ns/iter | insts/iter | allocs/iter | heap bytes/iter |
|---|---:|---:|---:|---:|---:|
| `bench_money_add` | 97.00 | 303.83 | 142.6 | 0 | 0 |
| `bench_money_mul` | 196.36 | 472.36 | 151.8 | 0 | 0 |
| `bench_money_allocate` | 1339.70 | 2099.49 | 877.8 | 3 | 208 |
| `bench_money_format` | 788.90 | 1349.36 | 597.3 | 0 | 0 |
| `bench_tax_tax_on` | 113.96 | 666.01 | 155.2 | 0 | 0 |
| `bench_tax_breakdown` | 260.68 | 473.27 | 362.5 | 0 | 0 |
| `bench_invoice_totals_20` | 13599.63 | 18058.15 | 11100.4 | 0 | 0 |
| `bench_proration_prorate` | 438.17 | 807.39 | 304.4 | 0 | 0 |
| `bench_proration_change_plan` | 748.76 | 1251.09 | 721.7 | 0 | 0 |
| `bench_usage_ingest` | 52.39 | 189.85 | 157.5 | 0 | 0 |
| `bench_usage_rate` | 231.72 | 2143.15 | 905.2 | 1 | 72 |
| `bench_audit_append` | 8466.66 | 19742.55 | 7724.7 | 10 | 1040 |
| `bench_audit_verify` | 36232.52 | 44217.88 | 15188.9 | 16 | 832 |
| `bench_fx_convert` | 836.01 | 1695.04 | 761.4 | 0 | 0 |
| `bench_format_money_glotte` | 1767.45 | 4975.06 | 2068.2 | 1 | 64 |
| `bench_pdf_render_invoice` | 126329.98 | 300119.85 | 62045.8 | 77 | 15704 |

Every row reports `buffer_copies = 0` and `peak_rss <= 1.7 MiB`.

## SLO budgets (`slo.toml`)

| Budget key | Budget (ns) | Baseline median (ns) | Verdict |
|---|---:|---:|---|
| `budget_ns_add` | 250 | 97.00 | pass |
| `budget_ns_mul` | 2000 | 196.36 | pass |
| `budget_ns_tax_on` | 279 | 113.96 | pass |
| `budget_ns_tax_breakdown` | 1031 | 260.68 | pass |
| `budget_ns_invoice_totals_20` | 12806 | 13599.63 | **over (1.06x)** |
| `budget_ns_proration_prorate` | 723 | 438.17 | pass |
| `budget_ns_proration_change_plan` | 2113 | 748.76 | pass |
| `budget_ns_usage_ingest` | 209 | 52.39 | pass |
| `budget_ns_usage_rate` | 435 | 231.72 | pass |
| `budget_ns_audit_append` | 32754 | 8466.66 | pass |
| `budget_ns_audit_verify` | 69882 | 36232.52 | pass |
| `budget_ns_fx_convert` | 1388 | 836.01 | pass |
| `budget_ns_format_money_glotte` | 2931 | 1767.45 | pass |
| `budget_ns_pdf_render_invoice` | 135312 | 126329.98 | pass |

Heap budgets: `max_heap_allocs_add = 0` (measured 0) and `max_heap_allocs_mul = 0`
(measured 0) both hold.

`bench_invoice_totals_20` is the only budget reported over on this baseline. The run was
taken while other lanes were compiling on the same machine (load average > 100): the same
benchmark measured 4268.5 ns median in `bench/ledger.jsonl` and ranged from ~1.6 us to
~19 us across repeated runs here with a constant instruction count (11100 insts/iter),
which is wall-clock contention, not a code regression. It is recorded as unmet rather than
lowering the budget; re-measure on an idle machine before ratcheting.

## Compare caveat

`blood bench weregild.bench --compare bench/baseline.json` exits 1 with
`CHECKSUM_MISMATCH` lines on this toolchain when the calibrated iteration count differs
between the saved and comparing runs. Every benchmark's return value is an accumulator
over the timed loop (`acc = acc.wrapping_add(...)`), so its checksum equals the per-step
value times the number of iterations; the iteration count is recalibrated per run from
wall-clock time and moves by a factor of two or more under concurrent load. Instruction
counts and allocation counts stayed flat across the compare runs, and the only other
messages were `wall_suspect` (wall ratio with instruction count held). There is no
instruction, allocation or copy-count regression; the checksum guard is exercised by
the iteration count, so pass `--samples 8 --warmup-ms 50 --min-ms 50` on both sides and
re-run on an idle machine.

## Profile findings (alloc / static)

- `blood profile weregild.bench.bench_pdf_render_invoice --static`:
  34/34 objects scanned, 552 functions, 173.5 KiB, 47,852 insns, 3,186 calls, 6,921
  branches; trap-calls 336/3,186 (10.5%), `brk #1` 18. Largest functions:
  `bench_pdf_render_invoice` 6.9 KiB (5.4% of L1I), `build_pages` 6.1 KiB (4.8%),
  `push_text` 3.1 KiB. Top static findings are `LoopTrap` bounds-check calls
  (`__blood_trap_common` count 22) and integer-overflow traps in `std.rt.arena_grow`.
- `blood profile weregild.bench.bench_money_add --static`:
  same 34-object census; `bench_money_add` is 2.1 KiB (539 insns, 3 traps, 0 spills).
- `blood profile ... --alloc` is not supported for bench entries: the bench entry takes a
  `mut b: Bencher` parameter and the profile emitter rejects it
  (`[lower] rejected emit: program entry takes no parameters`). Per-benchmark allocation
  data is recorded in `bench/baseline.json` (`allocs`, `heap_bytes`, `buffer_copies`
  columns above): the pure money hot paths (`add`, `mul`, `tax`, `proration`,
  `fx_convert`, `invoice_totals_20`, `usage_ingest`, `money_format`) report zero heap
  allocations and zero buffer copies.
