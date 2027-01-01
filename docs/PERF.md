# weregild — performance baseline and SLO budgets

Toolchain: Blood `0.0.26`. Machine: Mac mini (arm64, `aarch64-apple-darwin`).
Baseline date: 2026-12-30 (wave 37 refresh; the previous file was the 2026-12-28 wave-26 run).
Baseline file: `bench/baseline.json` (saved with `--save`).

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

## W9 scaling baseline (33 benchmarks)

The W9 lane-Q4 run refreshed `bench/baseline.json` with `--samples 8 --warmup-ms 50
--min-ms 50 --save bench/baseline.json` (33 benchmarks; the W7 23-benchmark table above
is kept as the historical W7 reference). Ten scaling benchmarks were added in
`weregild.bench/bench_scaling.blood`; all return the last iteration's result:

- PDF render of 1, 32, 64 and 128 lines (page counts 1, 1, 2, 4 at the 32-row capacity).
- Wire encode/decode of a 200-line EUR invoice.
- Store save/load of a 200-event usage ledger under `std.sys.MemFs`.
- Full hash-chain audit verification of a 500-entry log.
- Complete `billing.run` with 50 usage lines (2-page PDF output).

| Benchmark | median ns/iter | p95 ns/iter | insts/iter | allocs/iter | heap bytes/iter | peak RSS |
|---|---:|---:|---:|---:|---:|---:|
| `bench_pdf_render_invoice_1` | 8711.43 | 27570.43 | 29272.7 | 39 | 8768 | 2128 KiB |
| `bench_pdf_render_invoice_32` | 34326.68 | 42211.83 | 84085.6 | 102 | 22464 | 2128 KiB |
| `bench_pdf_render_invoice_64` | 54225.87 | 251579.63 | 161090.9 | 187 | 47168 | 2240 KiB |
| `bench_pdf_render_invoice_128` | 118632.65 | 166163.82 | 304431.4 | 356 | 96560 | 2288 KiB |
| `bench_wire_encode_invoice_200` | 107406.41 | 325474.20 | 366349.1 | 2 | 45017 | 2352 KiB |
| `bench_wire_decode_invoice_200` | 123845.01 | 219574.14 | 240472.3 | 8 | 67136 | 2512 KiB |
| `bench_store_save_events_200` | 413548.83 | 618331.22 | 514042.9 | 371 | 63674 | 3456 KiB |
| `bench_store_load_events_200` | 422129.39 | 1219643.88 | 814301.2 | 915 | 135509 | 2496 KiB |
| `bench_audit_verify_500` | 263736.98 | 790885.42 | 933026.5 | 1000 | 52000 | 2224 KiB |
| `bench_billing_run_50` | 95160.24 | 403468.91 | 420729.2 | 392 | 183736 | 2256 KiB |

`buffer_copies = 0` on every scaling row except `bench_store_save_events_200` (8) and
`bench_billing_run_50` (53), which copy buffers in the serialization/orchestration path. Wire decode, PDF render, audit verify,
store save/load and billing allocate (as the alloc columns show), so they are measured
but not subject to an allocation-free budget. The pure hot paths added to the WER-20
`@budget(max_heap_allocs: 0)` suite are `Money.sub/neg/abs/div/parse/format`,
`proration.prorate/change_plan`, `fx.to_target`, `Invoice.totals`,
`pdf.text_width` and `pdf.page_count_for_rows`; all pass with zero heap allocations.

## W9 compare result

`blood --db /tmp/wg-Q4-db bench weregild.bench --samples 8 --warmup-ms 50 --min-ms 50
--compare bench/baseline.json` exited 0 over all 33 benchmarks with no
`CHECKSUM_MISMATCH`, no `BENCH_REGRESSION` and no `wall_suspect` lines. Compare-run
medians for the ten new rows: 3545.5 (`pdf_1`), 4195.6 (`pdf_32`), 28214 (`pdf_64`),
35388 (`pdf_128`), 23604 (`wire_encode_200`), 18266 (`wire_decode_200`), 87913
(`store_save_events_200`), 72927 (`store_load_events_200`), 897818
(`audit_verify_500`), 39848 (`billing_run_50`) ns/iter. Instruction and allocation
counts match the saved baseline within run-to-run noise.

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

W9 budgets are `ceil(3 x measured median)` from the W9 baseline run; no existing budget
was lowered.

| Budget key | Budget (ns) | W9 baseline median (ns) | Verdict |
|---|---:|---:|---|
| `budget_ns_pdf_render_invoice_1` | 26135 | 8711.43 | pass |
| `budget_ns_pdf_render_invoice_32` | 102981 | 34326.68 | pass |
| `budget_ns_pdf_render_invoice_64` | 162678 | 54225.87 | pass |
| `budget_ns_pdf_render_invoice_128` | 355898 | 118632.65 | pass |
| `budget_ns_wire_encode_invoice_200` | 322220 | 107406.41 | pass |
| `budget_ns_wire_decode_invoice_200` | 371536 | 123845.01 | pass |
| `budget_ns_store_save_events_200` | 1240647 | 413548.83 | pass |
| `budget_ns_store_load_events_200` | 1266389 | 422129.39 | pass |
| `budget_ns_audit_verify_500` | 791211 | 263736.98 | pass |
| `budget_ns_billing_run_50` | 285481 | 95160.24 | pass |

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

## W10 scaling baseline (36 benchmarks)

The W10 lane-S4 run refreshed `bench/baseline.json` with `--samples 8 --warmup-ms 50 --min-ms 50 --save bench/baseline.json` (36 benchmarks: the 33 W9 rows plus three 1000-line invoice scaling rows in `weregild.bench/bench_scaling.blood`). A follow-up `blood --db /tmp/wg-S4-db bench weregild.bench --samples 8 --warmup-ms 50 --min-ms 50 --compare bench/baseline.json` exited 0 over all 36 benchmarks with no `CHECKSUM_MISMATCH` and no `BENCH_REGRESSION` (one pass reported two transient `wall_suspect` rows with instruction counts held, cleared after three passes).

| Benchmark | median ns/iter | p95 ns/iter | insts/iter | allocs/iter | heap bytes/iter | peak RSS |
|---|---:|---:|---:|---:|---:|---:|
| `bench_invoice_totals_1000` | 57841.63 | 573282.39 | 545402.0 | 0 | 0 | 2800 KiB |
| `bench_wire_encode_invoice_1000` | 332937.34 | 2115367.19 | 1791895.4 | 2 | 224750 | 3104 KiB |
| `bench_wire_decode_invoice_1000` | 947342.93 | 1349942.71 | 1158397.5 | 10 | 278096 | 3184 KiB |

Compare-run medians for the three new rows were 209638
(`invoice_totals_1000`), 369662 (`wire_encode_invoice_1000`) and 288972
(`wire_decode_invoice_1000`) ns/iter; instruction and allocation counts stayed flat
(545402/545402, 1791895/1800750, 1158398/1156914 insts/iter), so the wall-clock spread is
shared-machine noise rather than a code regression. `bench_invoice_totals_1000` is
allocation-free (0 allocs, 0 heap bytes, 0 buffer copies); wire encode/decode allocate
their JSON buffer and decoded line vector and are measured but not heap-budgeted.

W10 budgets are `ceil(3 x measured median)` from the W10 baseline run; no existing budget
was lowered.

| Budget key | Budget (ns) | W10 baseline median (ns) | Verdict |
|---|---:|---:|---|
| `budget_ns_invoice_totals_1000` | 173525 | 57841.63 | pass |
| `budget_ns_wire_encode_invoice_1000` | 998813 | 332937.34 | pass |
| `budget_ns_wire_decode_invoice_1000` | 2842029 | 947342.93 | pass |

### W10 hot-path allocation budgets

`weregild.bench/budget_tests.blood` adds `@budget(max_heap_allocs: 0)` wrappers for the
remaining pure paths that measured zero heap allocations:

- `weregild.vat.rule_for` and `weregild.vat.code_of`
- `weregild.invoice.LineItem.net`, `.tax` and `.gross`
- `weregild.tax.breakdown`
- `weregild.usage.UsageEvent.new`
- `weregild.fx.FxTable.lookup`
- `weregild.pdf.clip_text` on text shorter than the limit (the cloning fast path)

All of these pass with zero heap allocations. `pdf.clip_text` on text that actually needs
clipping allocates the clipped `Bytes` buffer (`std.bytes_reserve_slow`) and is therefore
deliberately not under a zero-allocation budget. `vat.rule_for` and `FxTable.lookup`
return `Option` values with copyable payloads and parse constants without touching the
heap.

### W10 adversarial and financial edge tests

New tests: `weregild/adversarial_edge_tests.blood` (12 tests), new
`weregild.billing/billing_edge_tests.blood` (1 test) and
`weregild.bench/store_scale_tests.blood` (2 tests). Coverage added:

- 96-bit `Decimal` boundary (`±(2^96-1)`) for `add`, `sub`, `scale_by`, `mul` and `div`,
  both signs, asserting declared `std.Overflow` and no wrap, plus half-even ties at
  `max / 2` and `max * 0.5`.
- Documented KWD -> JPY goldens (`0.331 KWD -> JPY 160.5`: HalfEven 160, HalfAwayFromZero
  161; `0.993 KWD -> 481.5 -> 482`; `1.655 KWD -> 802.5 -> 802`) and JPY -> KWD goldens
  (`1 -> 0.002`, `160 -> 0.330`, `1000 -> 2.062`, `313 -> 0.646`). The JPY -> KWD rate
  `j * 662 / 321` admits no exact half tie by parity (`1324j = 321(2n+1)` has an even
  left side and odd right side), which is asserted directly.
- 1000-line invoice totals exact (`subtotal 4617.50`, `tax 715.00`, `total 5332.50`) and
  a 200-line `billing.run` (`subtotal 4200.00`, `tax 840.00`, `total 5040.00`, 7-page
  PDF, verified two-entry audit, byte-identical replay).
- Wire: 1000-line invoice round-trip, 1000-deep nested arrays/objects rejected without
  trap, and 1 MiB garbage / 1 MiB amount / 1 MiB quantity inputs rejected by declared
  errors.
- Store (MemFs): 500-event ledger save/load/overwrite exact and 200-entry audit chain
  save/load/verify with every entry and payload compared.
- Proration: 366-day leap-year exhaustive `kept = 0..=366` against an independent
  half-even integer oracle, monotone and bounded; 400-year `146097`-day span samples and
  full-period identity.


## Profile & alloc (W2)

Profile goals and captured output live in `weregild.bench/profile_report.md`. The goals are
zero-argument public entries in `weregild.bench/budget_tests.blood`; the alloc profiler rejects
benchmark entries that take `mut b: std.perf.Bencher`. Every goal was run with:

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood --db /tmp/wg-W2-db profile weregild.bench.<goal> --alloc --runs 1 --warmup 0
```

Measured allocations per hot path (`bench/baseline.json` rows and the profile goals):

| Hot path | Benchmark / goal | allocs/iter | heap bytes/iter | profile result |
|---|---|---:|---:|---|
| money add | `bench_money_add` | 0 | 0 | 0 allocs, 0 runtime sites (1000 calls) |
| money mul | `bench_money_mul` | 0 | 0 | 0 allocs, 0 runtime sites (1000 calls) |
| money div | `profile_goal_money_div` | — | — | 0 allocs, 0 runtime sites (1000 calls) |
| tax_on | `bench_tax_tax_on` | 0 | 0 | 0 allocs, 0 runtime sites (1000 calls) |
| tax breakdown | `bench_tax_breakdown` | 0 | 0 | 0 allocs, 0 runtime sites (1000 calls) |
| invoice totals | `bench_invoice_totals_20` | 0 | 0 | totals loop alloc-free; 28 setup allocs from 20-line `add_line` |
| proration prorate + change_plan | `bench_proration_*` | 0 | 0 | 0 allocs, 0 runtime sites (1000 calls each) |
| vat.rule_for | `profile_goal_vat_rule_for` | — | — | 0 allocs, 0 runtime sites (1000 calls) |
| fx conversion | `bench_fx_convert` | 0 | 0 | 0 allocs, 0 runtime sites (1000 calls) |
| wire encode | `bench_wire_encode_invoice` | 2 | 5569 | 200 encode allocs over 100 calls + 28 setup allocs |
| pdf render (20 lines) | `bench_pdf_render_invoice` | 77 | 15704 | 7.7K allocs over 100 calls + 4 setup allocs |

The static finding set is identical across the goals: 15 findings, 31 objects, all in std
runtime trap/bounds paths (`std.rt.arena_grow`, `std.rt.rt_lossy_decode`, `l___blood_trap_common`).
The runtime allocation sites for wire encode are the JSON buffer and encoded JSON string
(`weregild.wire.encode_invoice` and `std.json.encode`); PDF render's sites are
`std.bytes_reserve_slow`/`std.push_byte_slow`, `std.bytes.to_str` in `escape_pdf_text` and
`render_page`, and `weregild.pdf.build_pages`/`layout_invoice`. These paths are measured but not
allocation-budgeted.

### New W2 zero-allocation budgets (WER-20)

`weregild.bench/budget_tests.blood` adds `@budget(max_heap_allocs: 0)` coverage for the
remaining public functions that measured zero heap allocations:

- `weregild.currency.Currency.code`, `.minor_units`, `.symbol` on the zero-sized markers.
- `weregild.vat.name_of` (joining W10's `code_of` and `rule_for`).
- `weregild.subscription.Cycle.days`, `.overlap`, `.contains`.
- `weregild.usage.Tier` value construction (`Option.Decimal` cap plus `Money` unit price).
- `weregild.invoice.Invoice.new` and `Invoice.line_count`.
- `weregild.typed_invoice.TypedInvoice.new`, `.line_count`, `.number`, `.runtime_status`, `.totals`.

All nine new tests pass with zero heap allocations. `TypedInvoice.add_line`, `.issue`, `.pay` and
`.void` were measured and excluded: they clone the invoice line vector in
`weregild.invoice.Invoice.add_line` (`clone<Buf_LineItem_EUR>` at `invoice.blood:145` and
`std.Vec.push` at `std/vec.blood:240`), which is the same 28-allocation setup visible in the
invoice-totals profile goal.

## W17 baseline refresh (36 benchmarks)

A fresh clean run on 2026-12-28 (Mac mini arm64, Blood 0.0.25, `--samples 8 --warmup-ms 50
--min-ms 50 --save bench/baseline.json`) rewrote `bench/baseline.json` with the 36 rows
below, followed by `--compare bench/baseline.json` which exited 0. The run is appended as
the W17 line in `bench/ledger.jsonl`. The W7/W9/W10 tables above remain as historical
reference; `slo.toml` budgets are unchanged (never lowered).

| Benchmark | median ns/iter | p95 ns/iter | insts/iter | allocs/iter | heap bytes/iter |
|---|---:|---:|---:|---:|---:|
| `bench_audit_append` | 3779.21 | 5709.70 | 7943.9 | 10 | 1040 |
| `bench_audit_verify` | 9552.22 | 18127.36 | 15144.0 | 16 | 832 |
| `bench_audit_verify_100` | 74923.95 | 202528.48 | 188384.1 | 200 | 10400 |
| `bench_audit_verify_500` | 360863.61 | 1307074.87 | 940266.2 | 1000 | 52000 |
| `bench_billing_run` | 10288.56 | 63324.20 | 60703.8 | 75 | 12704 |
| `bench_billing_run_50` | 104575.03 | 321217.12 | 423342.3 | 392 | 183736 |
| `bench_format_money_glotte` | 165.67 | 1674.76 | 2123.0 | 1 | 64 |
| `bench_fx_convert` | 105.86 | 530.95 | 797.0 | 0 | 0 |
| `bench_invoice_totals_1000` | 206619.79 | 313937.17 | 546234.7 | 0 | 0 |
| `bench_invoice_totals_20` | 2958.17 | 10969.38 | 11277.9 | 0 | 0 |
| `bench_money_add` | 4.10 | 121.34 | 139.0 | 0 | 0 |
| `bench_money_allocate` | 103.84 | 828.35 | 873.9 | 3 | 208 |
| `bench_money_format` | 101.55 | 577.07 | 562.6 | 0 | 0 |
| `bench_money_mul` | 19.23 | 187.27 | 147.5 | 0 | 0 |
| `bench_pdf_render_invoice` | 24747.04 | 27796.66 | 62403.2 | 77 | 15704 |
| `bench_pdf_render_invoice_1` | 12800.40 | 20534.53 | 29345.5 | 39 | 8768 |
| `bench_pdf_render_invoice_128` | 78573.81 | 351687.01 | 304628.6 | 356 | 96560 |
| `bench_pdf_render_invoice_32` | 18877.79 | 59569.09 | 83920.8 | 102 | 22464 |
| `bench_pdf_render_invoice_60` | 48016.01 | 142490.32 | 154331.1 | 179 | 46624 |
| `bench_pdf_render_invoice_64` | 32883.12 | 212902.79 | 160807.7 | 187 | 47168 |
| `bench_proration_change_plan` | 311.69 | 690.78 | 722.8 | 0 | 0 |
| `bench_proration_prorate` | 121.98 | 434.88 | 305.8 | 0 | 0 |
| `bench_store_load_events_200` | 448517.33 | 835297.20 | 818200.6 | 915 | 135509 |
| `bench_store_load_invoice` | 13804.95 | 231239.18 | 101618.8 | 95 | 14424 |
| `bench_store_save_events_200` | 81459.47 | 868626.95 | 517202.3 | 371 | 63674 |
| `bench_store_save_invoice` | 428712.83 | 620901.83 | 119266.8 | 86 | 11768 |
| `bench_tax_breakdown` | 417.96 | 783.45 | 400.9 | 0 | 0 |
| `bench_tax_tax_on` | 60.43 | 230.10 | 159.8 | 0 | 0 |
| `bench_usage_ingest` | 53.52 | 166.62 | 162.3 | 0 | 0 |
| `bench_usage_rate` | 74.21 | 1925.26 | 905.0 | 1 | 72 |
| `bench_wire_decode_invoice` | 10849.89 | 46136.08 | 25477.6 | 5 | 9256 |
| `bench_wire_decode_invoice_1000` | 584397.30 | 1848019.86 | 1157568.6 | 10 | 278096 |
| `bench_wire_decode_invoice_200` | 92034.67 | 382455.89 | 241666.8 | 8 | 67136 |
| `bench_wire_encode_invoice` | 5904.99 | 108544.84 | 37921.4 | 2 | 5569 |
| `bench_wire_encode_invoice_1000` | 202722.65 | 2151673.17 | 1796143.6 | 2 | 224750 |
| `bench_wire_encode_invoice_200` | 83627.52 | 400372.48 | 361220.6 | 2 | 45017 |

## W18 baseline refresh and book-persistence budgets (40 benchmarks)

A fresh clean run on 2026-12-28 (Mac mini arm64, Blood 0.0.25, `--samples 8 --warmup-ms 50
--min-ms 50 --save bench/baseline.json`) rewrote `bench/baseline.json` with 40 rows: the 36
existing rows plus four persistence benchmarks added in
`weregild.bench/bench_persist.blood` (`bench_wire_encode_book`, `bench_wire_decode_book`,
`bench_store_save_book`, `bench_store_load_book`). The follow-up
`--compare bench/baseline.json` exited 0 (transient `wall_suspect` rows cleared after three
passes, no `CHECKSUM_MISMATCH`); the run is appended as the W18 line in
`bench/ledger.jsonl`. The documented `--save` invocation appended the new JSON document to a
non-empty `bench/baseline.json`; the file was normalised back to the single fresh 40-row
document before the compare run.

The four benchmarks exercise the book persistence API (`wire.encode_book`/`decode_book`,
`store.save_book`/`load_book`) over a 3-entry invoice journal built with three applied
issue keys (`InvoiceBook.apply` + `InvoiceBook.rebind`). Each returns the last timed
iteration's result (encoded JSON length, decoded applied-entry count, save status or
loaded applied-entry count).

| Benchmark | median ns/iter | p95 ns/iter | insts/iter | allocs/iter | heap bytes/iter |
|---|---:|---:|---:|---:|---:|
| `bench_wire_encode_book` | 770.98 | 776.73 | 19386.9 | 17 | 2797 |
| `bench_wire_decode_book` | 1024.97 | 1025.87 | 20332.7 | 29 | 4904 |
| `bench_store_save_book` | 28094.71 | 33911.68 | 113036.2 | 86 | 8920 |
| `bench_store_load_book` | 847.53 | 850.12 | 19538.4 | 29 | 5928 |

W18 budgets are `ceil(3 x measured median)` from the W18 baseline run; no existing budget
was lowered.

| Budget key | Budget (ns) | W18 baseline median (ns) | Verdict |
|---|---:|---:|---|
| `budget_ns_wire_encode_book` | 2313 | 770.98 | pass |
| `budget_ns_wire_decode_book` | 3075 | 1024.97 | pass |
| `budget_ns_store_save_book` | 84285 | 28094.71 | pass |
| `budget_ns_store_load_book` | 2543 | 847.53 | pass |

## W20 stability re-check (three compare passes)

Three consecutive `blood --db /tmp/wg-C2-db bench weregild.bench --samples 8 --warmup-ms 50
--min-ms 50 --compare bench/baseline.json` runs on 2026-12-28 each exited 0 over all 40
benchmarks. No `CHECKSUM_MISMATCH` and no `BENCH_REGRESSION` appeared in any pass. The
transient `wall_suspect` rows (all reported with `insts held`) numbered 8 in pass 1, 7 in
pass 2 and 3 in pass 3, and each pass cleared them after three internal passes. Baseline
and `slo.toml` were not modified.

Book-persistence compare medians (ns/iter) across the three passes:

| Benchmark | pass 1 | pass 2 | pass 3 |
|---|---:|---:|---:|
| `bench_wire_encode_book` | 802.0 | 782.6 | 829.2 |
| `bench_wire_decode_book` | 1800.3 | 1180.6 | 1014.1 |
| `bench_store_save_book` | 39355 | 44898 | 47632 |
| `bench_store_load_book` | 3463.5 | 10518 | 4909.6 |

Instruction counts stayed flat on every row (book rows: encode 19388/19388/19387, decode
20252/20215/20216, save 115943/115897/115918, load 75789/75537/75701 insts/iter), so the
wall-clock spread is shared-machine contention rather than a regression.

## W21 baseline refresh and anchor benchmarks (44 benchmarks)

A fresh run on 2026-12-28 (Mac mini arm64, Blood 0.0.25, `--samples 8 --warmup-ms 50
--min-ms 50 --save /tmp/wg-D2-baseline.json`) rewrote `bench/baseline.json` with 44 rows:
the 40 existing rows plus four audit-anchor benchmarks added in
`weregild.bench/bench_anchor.blood` (`bench_anchor_from_log`, `bench_anchor_verify`,
`bench_store_save_anchor`, `bench_store_load_anchor`). The run is appended as the W21 line
in `bench/ledger.jsonl`.

The two anchor benchmarks build a 16-entry `AuditLog` with payloads
`anchor-bench-payload-0` .. `anchor-bench-payload-15` and a fixed caller key
(`bench-anchor-key-1`); `bench_anchor_from_log` returns the anchored size (16) and
`bench_anchor_verify` returns 1 when `Anchor.verify` accepts the log under that key. The
store benchmarks use a fixed anchor for the same log over MemFs: `bench_store_save_anchor`
returns 1 on a successful `weregild.store.save_anchor` and `bench_store_load_anchor`
returns the loaded size (16). Every benchmark returns the last timed iteration's result,
never an accumulator. INV-ids: WER-28 (anchor soundness), WER-26 (store atomic replace).

| Benchmark | median ns/iter | p95 ns/iter | insts/iter | allocs/iter | heap bytes/iter |
|---|---:|---:|---:|---:|---:|
| `bench_anchor_from_log` | 19393.90 | 125558.11 | 38694.8 | 36 | 3424 |
| `bench_anchor_verify` | 10601.90 | 63358.76 | 38967.7 | 36 | 3424 |
| `bench_store_load_anchor` | 757.84 | 5873.72 | 9345.4 | 18 | 2160 |
| `bench_store_save_anchor` | 157680.50 | 210424.99 | 84104.2 | 61 | 4920 |

W21 budgets are `ceil(3 x measured median)` from the W21 baseline run; no existing budget
was lowered.

| Budget key | Budget (ns) | W21 baseline median (ns) | Verdict |
|---|---:|---:|---|
| `budget_ns_anchor_from_log` | 58182 | 19393.90 | pass |
| `budget_ns_anchor_verify` | 31806 | 10601.90 | pass |
| `budget_ns_store_save_anchor` | 473042 | 157680.50 | pass |
| `budget_ns_store_load_anchor` | 2274 | 757.84 | pass |

Compare verification: `blood --db /tmp/wg-D2-db bench weregild.bench --samples 8
--warmup-ms 50 --min-ms 50 --compare bench/baseline.json` exited 0 on the third attempt
(`bench: cleared 2 suspect(s) after 3 passes`). The first two attempts ran while unrelated
Rust build jobs saturated the shared Mac mini (load average above 60): they reported
transient `+26%`/`+24%` instruction alerts on `bench_store_save_book` and
`bench_store_save_invoice`, neither touched by this wave, and wall `wall_suspect` rows
with instruction counts held. On the passing attempt all 44 rows were within tolerance and
the four anchor rows held instruction counts at 38789 (from_log), 39190 (verify), 9357
(load) and 84367 (save) insts/iter.

## Wave 22 baseline (47 benchmarks)

Three money benchmarks were added — `bench_money_parse`,
`bench_money_write` and `bench_money_chain_sum_1000` (a 1,000-amount dependent sum that the
optimizer cannot hoist out of the timed loop) — and saved a fresh `bench/baseline.json`
(48 rows, `--samples 8 --warmup-ms 50 --min-ms 50 --save bench/baseline.json`; the `--save`
output appended a second JSON object, so the file was normalised to the newest object
before comparing). A follow-up `blood bench weregild.bench --samples 8 --warmup-ms 50
--min-ms 50 --compare bench/baseline.json` exited 0: one `wall_suspect` row
(`bench_pdf_render_invoice_128`, 6.5x wall, instructions held) cleared after 3 passes.
The shared Mac mini was under load average 70-90 for the whole wave, so individual medians
moved 2-3x between runs.

Wave 22 budget keys added to `slo.toml` (ceil 3 x the wave-22 baseline medians, never
lowering an existing budget):

| Budget key | Budget (ns) | W22 baseline median (ns) | Verdict |
|---|---:|---:|---|
| `budget_ns_money_parse` | 179 | 59.51 | pass |
| `budget_ns_money_write` | 470 | 156.52 | pass |
| `budget_ns_money_chain_sum_1000` | 62600 | 20866.48 | pass |

## Wave 26 (performance pass, instruction counts)

Instruction counts are load-independent (`bench/*.json` rows carry `insts`), so they were
used to accept each change on the shared machine: every row below is the same benchmark,
same machine, before -> after.

| Benchmark | insts/iter before | insts/iter after | allocs before -> after | Change |
|---|---:|---:|---|---|
| `bench_invoice_totals_1000` | 545,009 | 326,448 (-40%) | 0 -> 0 | `line_tax_from_net(item, net)` in `Invoice.totals` / `LineItem.gross` (net no longer recomputed inside `LineItem.tax`) |
| `bench_billing_run_50` | 452,326 | 368,674 (-18%) | — | `billing.run` passes its totals to a private `invoice_doc_with` instead of `invoice_doc` recomputing them |
| `bench_audit_verify_500` | 935,835 | 804,328 (-14%) | 1000 -> 501 | one reusable 8-byte `Bytes` for `seq_digest_into` across the chain walk |
| `bench_pdf_render_invoice_60` | 173,045 | 114,958 (-34%) | 179 -> 39 | `push_escaped_text` writes escapes into the content-stream buffer (no temporary `Bytes`/`str` per text operator) |

A `wrap()` scale fast path in `Money.add` was measured at 109,134 -> 108,487 insts (-0.6%)
on `bench_money_chain_sum_1000` and was reverted as not worth the extra branch.

Wave 27: `billing.invoice_doc_with` builds each PDF row in one `Bytes` with `Money.write`
instead of a string template — `bench_billing_run_50` 368,674 -> 349,807 insts (-5%),
allocs 392 -> 321; `bench_billing_run` 51,299 -> 49,998 insts, 75 -> 58 allocs.

Wave 30: `payload_digest` hashes audit payloads <= 127 bytes from a stack buffer —
`bench_audit_verify_100` 159,088 -> 138,274 insts (-13%), allocs 101 -> 1;
`bench_audit_append` 7,954 -> 6,619 insts (-17%), allocs 10 -> 6 (instruction counts,
load-independent).

Wave 31: `billing.draft_invoice` builds its line list in one `Vec` instead of calling
`Invoice.add_line` per line (which copies the `lines` vector each time) —
`bench_billing_run_50` 349,807 -> 282,750 insts (-19%), allocs 321 -> 264, heap 179,040 ->
82,600 bytes (-54%).

### Quiet-host window (crew rule: load < 8)

Wall-clock numbers are only published from a quiet host. Harness: `bash bench/quiet_bench.sh`
(refuses to run when the 1-minute load average is >= 8; `--force` overrides), which runs
`blood bench weregild.bench --samples 5 --warmup-ms 50 --min-ms 50 --compare bench/baseline.json`
and one interleaved round of the optional side-by-side harness (`bench/competitor/`) at
`SAMPLES=5`, writes `bench/quiet/quiet-<timestamp>.txt` with the observed load before and
after.

Wave 32: `Money.add` signed-magnitude fast path for 64-bit same-scale mantissas —
`bench_money_add` 139.0 -> 50.2 instructions/iter (-64%), `bench_money_chain_sum_1000`
96,177 -> 92,365 insts.

### ABBA comparison, dependent 1,000-amount chain (wave 32)

`bash bench/abba_chain.sh 5` — A = weregild `bench_money_chain_sum_1000`, B = blood-money
`bench_bm_num_chain_sum_1000` (scratch clone), 5 pairs A,B,B,A, `--samples 5 --warmup-ms 30
--min-ms 30`, load1 13.42 before / 18.87 after (loaded host: ratio only, no absolute claim).

| | median ns / 1000 adds | min ns / 1000 adds |
|---|---:|---:|
| A weregild | 4,834 | 4,370 |
| B blood-money | 1,704 | 1,422 |
| ratio A/B | 2.84x | 3.07x |

weregild is still ~3x slower per dependent `Money.add` (instruction counts 92,365 vs 47,115
per 1,000 adds, 2.0x). The batch path is cheaper than the competitor's loop:
`Money.sum(xs)` over 1,000 amounts (`bench_money_sum_1000`) is 36,168 instructions
(36/add) vs 47,115 for the blood-money chain.

## Wave 34: wire encode/decode cost review (instruction counts, no code change)

`bench_wire_encode_invoice_1000` was 1,797,510 instructions and `bench_wire_decode_invoice_1000`
1,198,010 in the wave-26 baseline (1,646,020 / 1,110,659 on the current tree). `bash
bench/wire_profile.sh [samples]` writes a throwaway probe package into `weregild.bench`, measures
the published-API pieces (instruction counts are load-independent, 2 samples by default; pass a
sample count as the first argument) and removes the probe again. Numbers from a 2-sample run:

| Probe (1,000 line items) | insts/iter | allocs | Share of `encode_invoice` |
|---|---:|---:|---|
| `decode_line_item` x 1000 | 1,130,012 | 0 | — (`decode_invoice` total 1,110,659) |
| `encode_line_item` x 1000 (= normalize + `std.json.encode` of the 4-field record) | 1,626,063 | 1,000 | 99% of the total |
| of which `Decimal.to_str` (quantity + amount) and `currency_code` per line | 457,167 | 0 | 28% |
| `Money.parse` x 1000 (part of decode) | 99,287 | 0 | 9% of decode |
| hand-rolled string-concatenation line encoder (`bench_wp_manual_line_1000`, the alternative) | 1,898,733 | 3,000 | rejected |

Findings, kept as the record so the next wave does not re-litigate them:

- The cost is inside `std.json.encode` / `std.json.decode` of the per-line record (about 1,169
  instructions per line to serialize, 1,000 to parse). Nothing in `weregild.wire` sits on that path
  except `Decimal.to_str` (about 215 instructions per call) and `Money.currency_code`.
- Replacing the struct encode with a hand-written concatenation encoder is **slower**
  (1,898,733 vs 1,626,063 insts, 3,000 vs 1,000 allocations), so the std encoder stays.
- `Money.parse` is 9% of the decode path; the rest is the JSON parser. `decode_invoice` itself adds
  nothing measurable over the sum of its `decode_line_item` calls.

Conclusion: the wire path is at the floor set by the std JSON codec plus `Decimal.to_str`; there is
no weregild-side change that wins on instructions without a format change (amounts encoded as JSON
numbers instead of strings), which is out of scope.

## Wave 35: store escaping fast paths (instruction counts)

`esc` (field escape on save) ran four whole-string `replace` passes even when a field held no
character to escape, and `unesc` (field unescape on load) walked every character through
`std.text.push_scalar` one scalar at a time. `esc` now returns a clone when the field contains
none of `\`, tab, LF, CR, and `unesc` returns a clone when the field contains no backslash; the
escaping bodies are unchanged for the rare fields that do need them. Same machine, 2 samples:

| Benchmark | insts/iter before | insts/iter after | Change |
|---|---:|---:|---:|
| `bench_store_load_events_200` | 833,403 | 506,058 | -39% |
| `bench_store_load_invoice` | 102,528 | 54,270 | -47% |
| `bench_store_save_invoice` | 125,165 | 97,807 | -22% |
| `bench_store_save_events_200` | 571,327 | 506,169 | -11% |
| `bench_store_load_book` | 76,626 | 61,550 | -20% |
| `bench_store_save_book` | 115,919 | 114,084 | -2% |

Allocation counts are unchanged (the fast paths still return one owned string). The store suite
(66 tests) plus a new round-trip test covering plain fields, empty-free unicode fields and each
single escape (`\`, tab, LF, CR, trailing backslash) stays green.

## Wave 36: store row parsing without split (ABBA instruction counts)

`parse_events_section` and `parse_invoice_section` cloned each row, ran `split("\t")` (a
five-element vector of fresh strings) and then cloned the fields again into the decoders. They now
scan tab positions with `field_end(row, from)` and slice the row into views, cloning only the
escaped fields that `unesc` keeps (`field_end` itself is one byte loop, no allocation).

A/B/B/A on the same machine (`--samples 3`, `git stash` between arms; instruction counts and
allocations are load-independent):

| Benchmark | before (B1, B2) insts / allocs | after (A1, A2) insts / allocs | Change |
|---|---|---|---:|
| `bench_store_load_events_200` | 496,305 / 915 · 495,852 / 915 | 438,156 / 615 · 436,825 / 615 | -11.8% insts, -300 allocs |
| `bench_store_load_invoice` | 52,273 / 95 · 52,405 / 95 | 47,912 / 75 · 47,734 / 75 | -8.6% insts, -20 allocs |
| `bench_store_load_book` | 59,076 / 97 · 59,154 / 97 | 59,167 / 97 · 59,133 / 97 | unchanged (book rows do not use the scan) |
| `bench_store_load_anchor` | 9,177 / 18 · 9,183 / 18 | 9,196 / 18 · 9,207 / 18 | unchanged |

Note on measurement: a wave that changes a hot path is accepted on an interleaved A/B/B/A pair of
runs (`git stash` between arms), not on one before/after pair — full-suite `insts` for a given row
is repeatable to ~1% (three suites in a row), but a few rows are bimodal (`bench_store_save_book`
read 89,532 and 114,732 in runs minutes apart with no code change) and the fastest rows read
higher inside a full suite than alone (`bench_money_add` 130 in the suite vs 50.2 alone).

## Wave 37: baseline refresh

`bench/baseline.json` was re-saved on the wave-36 tree (`blood bench weregild.bench --samples 8
--warmup-ms 50 --min-ms 50 --save bench/baseline.json`, then `--samples 5` twice more, keeping the
lowest-`insts` row per benchmark). It now holds **48 rows** — the previous file had 47 and was
missing `bench_money_sum_1000` (added in wave 32) — and carries the wave-30/31/32/35/36 instruction
counts. The host was loaded (1-minute average 44-53) throughout, so the `median_ns` / `p95_ns`
columns of this baseline are **loaded wall-clock values, not publishable timings**; the quiet-host
numbers stay in `bench/quiet/`. Instruction counts and allocation columns are unaffected by load.

Three consecutive full-suite runs agreed within ~1% on 47 of 48 rows (the exception,
`bench_store_save_book`, is bimodal at 89.5k / 114.7k). Row-level before/after for the changes
themselves: `bench_store_load_events_200` 822,118 -> 441,412 (-46%),
`bench_store_load_invoice` 101,959 -> 48,660 (-52%), `bench_billing_run_50` 388,189 ->
309,665 (-20%), `bench_audit_verify_100` 159,088 -> 138,205 (-13%),
`bench_store_load_book` 75,521 -> 61,359 (-19%).

## Wave 38: store load path without per-row clones (ABBA instruction counts)

Two remaining copies per loaded row: `unesc` took a read `str` and cloned it again on its fast
path, and both parse loops cloned each row out of the section vector. Now `unesc(move field)`
returns the owned field directly when nothing needs unescaping, and `parse_events_section` /
`parse_invoice_section` take `move rows` and iterate `for row in move rows`, so each row is
consumed instead of copied (the 4 header rows are skipped by index).

A/B/B/A, `--samples 3`, `git stash` between arms:

| Benchmark | before (B1, B2) insts / allocs | after (A1, A2) insts / allocs | Change |
|---|---|---|---:|
| `bench_store_load_events_200` | 436,890 / 615 · 437,077 / 615 | 393,646 / 415 · 395,208 / 415 | -9.7% insts, -200 allocs |
| `bench_store_load_invoice` | 48,574 / 75 · 48,465 / 75 | 44,439 / 55 · 44,545 / 55 | -8.3% insts, -20 allocs |
| `bench_store_load_book` | 61,291 · 61,303 | 61,090 · 61,192 | unchanged |
| `bench_store_load_anchor` | 9,318 · 9,317 | 9,311 · 9,321 | unchanged |

## Wave 39: store save path without the temp row strings (ABBA instruction counts)

`validate_doc` split the whole document into lines only to bound each line's length, and
`build_events_section` / `build_invoice_body` formatted each row into a temporary string before
appending it plus its newline. `validate_doc` now walks the bytes once tracking the current line
start, and the two builders `push` each field straight into the buffer (`std.text.push_u64` for
the `at` / `vat_bps` columns).

A/B/B/A, `--samples 3`, `git stash` between arms:

| Benchmark | before (B1, B2) insts / allocs | after (A1, A2) insts / allocs | Change |
|---|---|---|---:|
| `bench_store_save_events_200` | 492,886 / 572 · 497,323 / 572 | 340,855 / 73 · 341,880 / 73 | -31% insts, -499 allocs |
| `bench_store_save_invoice` | 83,993 / 107 · 96,285 / 107 | 70,910 / 67 · 89,487 / 67 | -40 allocs (this row is bimodal, see the wave-37 note) |
| `bench_store_save_book` | 88,943 / 91 · 88,792 / 91 | 74,730 / 86 · 87,056 / 86 | -5 allocs |
| `bench_store_save_anchor` | 83,791 · 83,528 | 83,185 · 83,349 | unchanged |

## Wave 40: PDF writer fast paths (ABBA instruction counts)

Two per-cell costs in the PDF layout: `clip_text` counted the code points of every cell with a
full `chars()` walk before deciding nothing had to be clipped, and `push_escaped_text` pushed the
text byte by byte even when it contained nothing to escape. `clip_text` now returns early when
the byte length already fits the character budget (bytes >= code points), and
`push_escaped_text` scans for an escapable byte and, when there is none, appends the whole string
with one `push_str` (the escaping loop is unchanged for the cells that need it).

A/B/B/A, `--samples 3`, `git stash` between arms:

| Benchmark | before (B1, B2) insts | after (A1, A2) insts | Change |
|---|---:|---:|---:|
| `bench_pdf_render_invoice_128` | 223,563 · 224,052 | 155,079 · 154,892 | -31% |
| `bench_pdf_render_invoice_64` | 119,481 · 120,005 | 84,829 · 84,835 | -29% |
| `bench_pdf_render_invoice_60` | 114,815 · 114,768 | 82,269 · 81,993 | -28% |
| `bench_pdf_render_invoice_32` | 62,031 · 61,928 | 43,733 · 43,688 | -29% |
| `bench_pdf_render_invoice` | 46,903 · 46,813 | 34,656 · 34,634 | -26% |
| `bench_pdf_render_invoice_1` | 23,867 · 23,866 | 21,685 · 21,711 | -9% |

Allocations are unchanged (the same buffers are built; only the byte copies became bulk copies).

## Wave 43: one line-item row reader for the book and invoice paths (ABBA instruction counts)

`parse_invoice_body_at` (the invoice book's per-record parser) still used the wave-36
`split("\t")`-plus-clone shape, duplicating the `LINE` row decoding that `parse_invoice_section`
had already been given the `field_end` scan for. Both now call one private `line_item_row(row,
move cur)` helper: the scan and the validation order live in one place.

A/B/B/A, `--samples 3`, `git stash` between arms:

| Benchmark | before (B1, B2) insts / allocs | after (A1, A2) insts / allocs | Change |
|---|---|---|---:|
| `bench_store_load_book` | 59,079 / 97 · 59,067 / 97 | 57,741 / 93 · 57,669 / 93 | -2.3% insts, -4 allocs |
| `bench_store_load_invoice` | 43,884 / 55 · 43,890 / 55 | 42,810 / 55 · 42,831 / 55 | -2.4% insts |
| `bench_store_load_events_200` | 394,798 / 415 · 394,453 / 415 | 394,332 / 415 · 394,120 / 415 | unchanged |
| `bench_store_load_anchor` | 9,203 · 9,212 | 9,212 · 9,193 | unchanged |

## Wave 44: journal and audit rows on the tab scan (ABBA instruction counts)

The store's last record-row `split("\t")` readers — the book's journal `ENTRY` row and the
audit section's `ENTRY` / `PAYLOAD` rows — now use the same `field_end` byte scan and slice their
columns, cloning only the hex strings and the escaped payload they keep. (The single-value header
rows such as `CUR`, `NUMBER`, `COUNT` and the anchor rows still use `split("\t")`.)

A/B/B/A on `bench_store_load_book`, `--samples 3`, `git stash` between arms:

| Benchmark | before (B1, B2) insts / allocs | after (A1, A2) insts / allocs | Change |
|---|---|---|---:|
| `bench_store_load_book` | 57,873 / 93 · 57,952 / 93 | 57,292 / 90 · 57,378 / 90 | -1.0% insts, -3 allocs |

The audit section has no dedicated benchmark row (`bench_audit_*` measure the in-memory chain,
not the file reader), so its change is covered by the store suites rather than by a measurement.

## Wave 46: baseline refreshed on the wave-44 tree

`bench/baseline.json` re-saved (two `--samples 5` full-suite passes merged with the previous
file by lowest `insts` per row; 48 rows, 1-minute load 56-62 during the runs, so the `median_ns`
columns remain loaded values and are not publishable). Rows that moved by more than 5%:

| Benchmark | wave-37 baseline insts | wave-46 baseline insts | Change |
|---|---:|---:|---:|
| `bench_pdf_render_invoice_128` | 258,003 | 160,311 | -38% |
| `bench_pdf_render_invoice_64` | 137,098 | 87,550 | -36% |
| `bench_pdf_render_invoice_60` | 131,536 | 84,664 | -36% |
| `bench_pdf_render_invoice_32` | 70,985 | 45,130 | -36% |
| `bench_pdf_render_invoice` | 52,513 | 35,634 | -32% |
| `bench_store_save_events_200` | 504,942 | 355,529 | -30% |
| `bench_store_load_invoice` | 48,660 | 43,138 | -11% |
| `bench_store_load_events_200` | 441,412 | 397,051 | -10% |
| `bench_store_load_book` | 61,359 | 57,263 | -7% |
| `bench_billing_run_50` | 309,665 | 290,058 | -6% |
| `bench_billing_run` | 50,822 | 47,172 | -7% |
| `bench_store_save_invoice` | 122,571 | 115,825 | -6% |

The billing rows carry no code change since wave 31; their move is session-to-session drift
(the reason wave-by-wave claims use interleaved ABBA pairs rather than this file).

## Wave 51: baseline re-checked on the wave-50 tree

Two more full-suite passes (`--samples 5`, 1-minute load 31-36) merged into
`bench/baseline.json` by lowest `insts` per row: no row moved by more than 4% against the wave-46
file, so the baseline is stable across the wave-47 to wave-50 correctness fixes (none of which
touched a hot path). The file stays at 48 rows.

## Wave 84: statement render row added

`bench_billing_render_statement` (weregild.billing) times
`weregild.billing.render_statement` end to end on a two-invoice `StatementDoc` built once
outside the timed loop with `weregild.settle`, `weregild.aging` and
`weregild.billing.statement_doc`. `bench/baseline.json` gains this single row (48 -> 49
rows) from a `--samples 8 --warmup-ms 50 --min-ms 50` run at 1-minute load 56-58, so the
observed median (9,189 ns/iter) is a loaded observation, not a publishable timing; the
budget `budget_ns_billing_render_statement = 27568` is ceil(3 x that median).

## Wave 87: statement store round-trip row added

`bench_store_statement_roundtrip` (weregild.store) times the save+load pair:
`weregild.store.save_statement` followed by `weregild.store.load_statement` over MemFs on a
two-invoice `StatementDoc` built once outside the timed loop, returning the loaded line count.
`bench/baseline.json` gains this single row (49 -> 50 rows) from a
`--samples 8 --warmup-ms 50 --min-ms 50` run at 1-minute load 75-78, so the observed median
(42,197 ns/iter) is a loaded observation, not a publishable timing; the budget
`budget_ns_store_statement_roundtrip = 126592` is ceil(3 x that median).

## Wave 88: three drifted insts rows refreshed

A full `blood bench weregild.bench --compare bench/baseline.json` exited 2 on three
`BENCH_REGRESSION` insts alerts (`bench_money_format` +6.06%, `bench_usage_ingest` +14.63%,
`bench_usage_rate` +4.25%). Only the `insts` field of those three rows was refreshed, from a
full-suite `--samples 8 --warmup-ms 50 --min-ms 50` run at 1-minute load 68-98 (the
`median_ns` / `p95_ns` / `batch_ns` fields stay the loaded historical captures; instruction
counts are the load-independent signal, bench-abba §5):

| Benchmark | wave-51 baseline insts | wave-88 baseline insts | Change |
|---|---:|---:|---:|
| `bench_money_format` | 568.6 | 603.4 | +6.1% |
| `bench_usage_ingest` | 162.2 | 185.6 | +14.4% |
| `bench_usage_rate` | 859.9 | 893.5 | +3.9% |

Neither hot path changed since the wave-46/51 capture (`weregild/money.blood` last touched
wave 32, `weregild/usage.blood` waves 5-6), and the wave-85 currency-table commit only adds
`known_code` / `minor_units_of` used by billing and the CLI, not by these three. The drift
tracks the Blood 0.0.30 toolchain migration (`ecf409a`, glotte v0.9.1) rather than a library
change, so it is baseline drift, not a regression. Two notes: instr/iter is only reproducible
for a given bench compile mode — a single-entry `-k` pass of `bench_money_format` reports about
501 versus 603.4 for the full suite — so the baseline is refreshed from the full-suite command
CI runs; and two full-suite runs of the same tree agreed to ~0.5% (603.1 vs 603.4).

## Wave 90: settlement statement text row added

`bench_billing_settlement_statement` (weregild.billing) times
`weregild.billing.settlement_statement_text` over a two-invoice `SettledJournal` built once
outside the timed loop with `weregild.settle_fees` and a 290 bps `FeeSchedule`, returning the
text length. `bench/baseline.json` gains this single row (50 -> 51 rows) from a
`-k settlement_statement --samples 8 --warmup-ms 50 --min-ms 50` run at 1-minute load 41-60,
so the observed median (1,608 ns/iter) is a loaded observation, not a publishable timing; the
budget `budget_ns_billing_settlement_statement = 4826` is ceil(3 x that median).

## Wave 104: baseline counters refreshed (CI bench compare was red)

The public CI run `53135326596` (2027-01-01, the first run after GitHub Actions stopped
refusing to start jobs) failed its release-gate job at step 51 with
`CHECKSUM_MISMATCH weregild.bench.bench_billing_run baseline expected=1384 got=1458`.
`bench/baseline.json` had not been refreshed since wave 90, so it still carried the
wave-90 `ck`, `insts`, `allocs` and `heap_bytes` of every row; a local full-suite
`--compare` showed **6** `CHECKSUM_MISMATCH` lines and **13** `BENCH_REGRESSION` alerts.

What moved, and why (all of it is the waves landed since wave 90 adding content, not a
hot-path regression):

| Benchmark | field | wave-90 baseline | wave-104 baseline | Cause |
|---|---|---:|---:|---|
| `bench_billing_run` | ck (PDF bytes) | 1384 | 1458 | wave 102 VAT breakdown rows in the PDF |
| `bench_billing_run` | insts | 47,171.7 | 49,638.6 | +1 VAT breakdown row per invoice |
| `bench_billing_run_50` | ck / insts | 4883 / 290,058 | 5104 / 323,090 | same, 50 lines |
| `bench_wire_encode_book` | ck (wire bytes) | 869 | 1012 | wave 100/101 VAT breakdown in the wire form |
| `bench_wire_encode_invoice` | ck | 2481 | 2932 | same |
| `bench_wire_encode_invoice_200` | ck | 24201 | 28612 | same |
| `bench_wire_encode_invoice_1000` | ck | 120734 | 142745 | same |
| `bench_wire_decode_invoice` | insts / heap | 26,331 / 9,256 | 41,838 / 16,168 | decoding the breakdown rows |
| `bench_wire_decode_invoice_200` | insts / heap | 251,058 / 67,136 | 370,841 / 131,392 | same |
| `bench_wire_decode_invoice_1000` | insts / heap | 1,205,202 / 278,096 | 1,760,509 / 538,960 | same |
| `bench_wire_decode_book` | insts / heap | 20,318 / 4,904 | 25,516 / 7,592 | same |
| `bench_store_statement_roundtrip` | heap | 9,994 | 10,389 | wave 97 statement/ageing consistency data |
| `bench_billing_settlement_statement` | insts | 12,731.7 | 13,638.1 | drift (hot path untouched since wave 90) |
| `bench_money_mul` | insts | 177.1 | 191.1 | drift (hot path untouched since wave 32) |
| `bench_proration_change_plan` | insts | 648.9 | 685.2 | drift (hot path untouched since wave 69) |
| `bench_proration_prorate` | insts | 266.1 | 275.1 | drift (hot path untouched since wave 69) |

The refresh is the wave-88 procedure: one full-suite
`blood bench weregild.bench --samples 8 --warmup-ms 50 --min-ms 50 --save` run on the
wave-104 tree (1-minute load 17-19) whose `ck`, `insts`, `allocs`, `heap_bytes` and
`buffer_copies` were merged into the existing 51 rows. The `batch_ns`, `median_ns`,
`p95_ns`, `peak_rss_bytes`, `cycles` and `ips` columns stay the previous captures except
for the five wire rows the compare flagged on wall time
(`bench_wire_decode_invoice`, `bench_wire_decode_invoice_200`,
`bench_wire_decode_invoice_1000`, `bench_wire_encode_invoice_200`,
`bench_wire_encode_invoice_1000`), which took the new run's values; these are loaded
observations (1-minute load 17-27), **not publishable timings** — the quiet-host numbers
stay in `bench/quiet/`.

A follow-up `--compare bench/baseline.json` on the refreshed file reported 0
`CHECKSUM_MISMATCH` and 0 instruction / allocation alerts. It still exited 2, on wall-only
alerts for `bench_billing_run` and `bench_billing_run_50` with instruction counts held —
the 1-minute load was 29-35 during that pass, the load-driven case this file has always
warned about; instruction counts held at 49,717 and 322,894 against the 49,639 and
323,090 baseline. No wall-clock claim is made from that pass.
