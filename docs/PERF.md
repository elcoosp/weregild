# weregild — performance baseline and SLO budgets

Toolchain: Blood `0.0.25`. Machine: Mac mini (arm64, `aarch64-apple-darwin`).
Baseline date: 2026-12-28. Baseline file: `bench/baseline.json` (saved with `--save`).

## Commands

```sh
export PATH="$HOME/.blood/bin:$PATH"

# record the baseline (8 samples, 50 ms warmup, 50 ms minimum per sample)
blood --db /tmp/wg-N1-db bench weregild.bench \
  --samples 8 --warmup-ms 50 --min-ms 50 --save bench/baseline.json

# compare against it (same sampling flags)
blood --db /tmp/wg-N1-db bench weregild.bench \
  --samples 8 --warmup-ms 50 --min-ms 50 --compare bench/baseline.json

# static profile of the two hottest benchmarks
blood --db /tmp/wg-N1-db profile weregild.bench.bench_pdf_render_invoice --static
blood --db /tmp/wg-N1-db profile weregild.bench.bench_money_add --static
```

`--save` accepts a path; it writes the JSON baseline to `bench/baseline.json` directly
(`saved baseline: bench/baseline.json`). No copy step is needed.

## Checksum determinism (W7)

Benchmarks return the **last timed iteration's result**, never an accumulator over the timed
loop. The calibrated iteration count depends on wall-clock time and differs between runs; an
accumulator made the return value (checksum) iteration-dependent and produced
`CHECKSUM_MISMATCH` lines in `blood bench --compare` even with identical instruction and
allocation counts. Every benchmark now assigns `last = <result of the iteration>` and returns
`last` once after the loop, so the checksum is a pure function of the workload while the
compiler still observes the result of every iteration.

Verified with the exact commands above: `--save bench/baseline.json` exits 0 and the
subsequent `--compare bench/baseline.json` exits 0 with no `CHECKSUM_MISMATCH`. Under
concurrent lane load one compare run reported transient `wall_suspect` lines (two benches,
cleared after three passes) and another emitted a wall-only `BENCH_REGRESSION` alert for
`bench_format_money_glotte` with instruction counts held (2139.6 vs 2140.7 insts/iter); no
iteration-dependent checksum mismatch occurred in any run.

## Baseline numbers (W7, 23 benchmarks)

| Benchmark | median ns/iter | p95 ns/iter | insts/iter | allocs/iter | heap bytes/iter |
|---|---:|---:|---:|---:|---:|
| `bench_audit_append` | 1211.99 | 22735.86 | 7914.9 | 10 | 1040 |
| `bench_audit_verify` | 16241.73 | 24743.82 | 15565.3 | 16 | 832 |
| `bench_audit_verify_100` | 15210.29 | 327240.56 | 192044.4 | 200 | 10400 |
| `bench_billing_run` | 13482.95 | 46600.20 | 60115.0 | 75 | 12704 |
| `bench_format_money_glotte` | 188.83 | 630.69 | 2140.7 | 1 | 64 |
| `bench_fx_convert` | 200.05 | 638.44 | 774.6 | 0 | 0 |
| `bench_invoice_totals_20` | 2125.05 | 5106.89 | 11270.9 | 0 | 0 |
| `bench_money_add` | 19.77 | 55.30 | 142.3 | 0 | 0 |
| `bench_money_allocate` | 231.90 | 882.48 | 872.0 | 3 | 208 |
| `bench_money_format` | 202.75 | 408.40 | 560.4 | 0 | 0 |
| `bench_money_mul` | 43.50 | 78.28 | 147.7 | 0 | 0 |
| `bench_pdf_render_invoice` | 21551.34 | 73865.53 | 62264.4 | 77 | 15704 |
| `bench_pdf_render_invoice_60` | 43427.45 | 135819.58 | 153853.1 | 179 | 46624 |
| `bench_proration_change_plan` | 25.27 | 2426.39 | 632.7 | 0 | 0 |
| `bench_proration_prorate` | 97.54 | 200.97 | 259.0 | 0 | 0 |
| `bench_store_load_invoice` | 36972.31 | 174767.90 | 101508.4 | 95 | 14424 |
| `bench_store_save_invoice` | 350204.53 | 575008.14 | 118411.7 | 86 | 11768 |
| `bench_tax_breakdown` | 113.53 | 486.66 | 402.8 | 0 | 0 |
| `bench_tax_tax_on` | 85.02 | 326.28 | 159.8 | 0 | 0 |
| `bench_usage_ingest` | 76.17 | 208.97 | 175.9 | 0 | 0 |
| `bench_usage_rate` | 517.01 | 977.83 | 874.2 | 1 | 72 |
| `bench_wire_decode_invoice` | 6038.96 | 59196.21 | 25519.1 | 5 | 9256 |
| `bench_wire_encode_invoice` | 9669.16 | 45906.60 | 37852.4 | 2 | 5569 |

Every row reports `buffer_copies = 0` and `peak_rss <= 2.2 MiB`.

The store benchmarks run under `std.sys.MemFs`: `blood bench` excludes entries declaring
`needs` and refuses host layers inside a benchmark body, so only a non-host layer can be
provided. They measure the store's exact serialization, parsing and atomic write path minus
physical disk latency. `bench_pdf_render_invoice_60` paginates at the 32-row page capacity
(2 pages, `Page 1 of 2` / `Page 2 of 2`).

## SLO budgets (`slo.toml`)

Budgets from earlier phases are unchanged. W7 budgets are `ceil(3 x measured median)` from
the W7 baseline run.

| Budget key | Budget (ns) | Baseline median (ns) | Verdict |
|---|---:|---:|---|
| `budget_ns_add` | 250 | 19.77 | pass |
| `budget_ns_mul` | 2000 | 43.50 | pass |
| `budget_ns_tax_on` | 279 | 85.02 | pass |
| `budget_ns_tax_breakdown` | 1031 | 113.53 | pass |
| `budget_ns_invoice_totals_20` | 12806 | 2125.05 | pass |
| `budget_ns_proration_prorate` | 723 | 97.54 | pass |
| `budget_ns_proration_change_plan` | 2113 | 25.27 | pass |
| `budget_ns_usage_ingest` | 209 | 76.17 | pass |
| `budget_ns_usage_rate` | 435 | 517.01 | **over (1.19x)** |
| `budget_ns_audit_append` | 32754 | 1211.99 | pass |
| `budget_ns_audit_verify` | 69882 | 16241.73 | pass |
| `budget_ns_fx_convert` | 1388 | 200.05 | pass |
| `budget_ns_format_money_glotte` | 2931 | 188.83 | pass |
| `budget_ns_pdf_render_invoice` | 135312 | 21551.34 | pass |
| `budget_ns_billing_run` | 40449 | 13482.95 | pass |
| `budget_ns_store_save_invoice` | 1050614 | 350204.53 | pass |
| `budget_ns_store_load_invoice` | 110917 | 36972.31 | pass |
| `budget_ns_wire_encode_invoice` | 29008 | 9669.16 | pass |
| `budget_ns_wire_decode_invoice` | 18117 | 6038.96 | pass |
| `budget_ns_pdf_render_invoice_60` | 130283 | 43427.45 | pass |
| `budget_ns_audit_verify_100` | 45631 | 15210.29 | pass |

Heap budgets: `max_heap_allocs_add = 0` (measured 0) and `max_heap_allocs_mul = 0`
(measured 0) both hold.

`budget_ns_usage_rate` is the only budget reported over on this baseline: 517.01 ns median
against the H-W2 budget of 435 ns (measured 144.7 ns in the H-W2 ledger). The same benchmark
measured 31.27 ns in the W7 compare run immediately afterward with a constant instruction
count (871-874 insts/iter), so this is wall-clock contention on a shared machine, not a code
regression. It is recorded as unmet rather than lowering the budget; re-measure on an idle
machine before ratcheting.

## Wall-clock noise caveat

The machine is shared with other concurrent lanes, so per-run medians move by a factor of
two or more on some rows (for example `bench_audit_verify_100` measured 15.2 us in the saved
baseline and 198.8 us in the compare run with 192k vs 192k insts/iter; `bench_billing_run`
measured 13.5 us vs 42.4 us with 60k vs 60k insts/iter). Instruction and allocation counts
stay flat; the compare command reports transient `wall_suspect` rows and clears them after
additional passes. Judge regressions by instruction/allocation counts and re-measure on an
idle machine.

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
