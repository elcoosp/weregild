# weregild.bench — W2 profile & allocation report

Toolchain: Blood `0.0.25`. Machine: Mac mini (arm64, `aarch64-apple-darwin`). Date: 2026-12-28.

The profile goals are the public zero-argument entries `weregild.bench.profile_goal_*` in `weregild.bench/budget_tests.blood`. They mirror the benchmark hot paths; benchmark entries themselves take `mut b: std.perf.Bencher` and are rejected by the profile emitter (`program entry takes no parameters`).

## Exact command

Every goal used the same command shape (run from the repository root):

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood --db /tmp/wg-W2-db profile weregild.bench.<goal> --alloc --runs 1 --warmup 0
```

The `--alloc` mode is hybrid: it prints the static census/findings of the profiled binary and the runtime allocation sites.

## Allocation summary

| Goal | Workload | Static findings | Runtime allocs | Runtime sites | Note |
|---|---|---:|---:|---:|---|
| `profile_goal_money_add` | 1000 Money.add calls | 15 | 0 | 0 | 1000 Money.add calls; no allocation. |
| `profile_goal_money_mul` | 1000 Money.mul calls | 15 | 0 | 0 | 1000 Money.mul calls; no allocation. |
| `profile_goal_money_div` | 1000 Money.div calls | 15 | 0 | 0 | 1000 Money.div calls; no allocation. |
| `profile_goal_tax_on` | 1000 tax.tax_on calls | 15 | 0 | 0 | 1000 tax.tax_on calls; no allocation. |
| `profile_goal_tax_breakdown` | 1000 tax.breakdown calls | 15 | 0 | 0 | 1000 tax.breakdown calls; no allocation. |
| `profile_goal_invoice_totals` | 1000 Invoice.totals calls | 15 | 28 | 2 | 1000 Invoice.totals calls; the 28 allocations are the 20-line invoice setup via Invoice.add_line (not the totals loop). |
| `profile_goal_proration` | 1000 prorate + 1000 change_plan calls | 15 | 0 | 0 | 1000 prorate + 1000 change_plan calls; no allocation. |
| `profile_goal_vat_rule_for` | 1000 vat.rule_for calls | 15 | 0 | 0 | 1000 vat.rule_for calls; no allocation. |
| `profile_goal_fx_convert` | 1000 fx.to_target calls | 15 | 0 | 0 | 1000 fx.to_target calls; no allocation. |
| `profile_goal_wire_encode` | 100 encode_invoice calls | 15 | 228 | 4 | 100 encode_invoice calls; 19 setup allocations + 200 encode allocations (2 per call) + 9 vector-push setup allocations = 228. |
| `profile_goal_pdf_render` | 100 render_invoice calls | 15 | 7.7K | 10 | 100 render_invoice calls; 4 setup allocations + render allocations (77 per call in baseline, recorded as 7.7K total in the rounded profile display). |

Baseline `bench/baseline.json` rows agree with the profile for the benchmarks that have one: the pure paths (`money_add`, `money_mul`, `tax_on`, `tax_breakdown`, `invoice_totals_20`, `proration_prorate`, `proration_change_plan`, `fx_convert`, `usage_ingest`, `money_format`) record `allocs = 0`, `heap_bytes = 0`, `buffer_copies = 0`; wire encode records 2 allocs/iter and PDF render records 77 allocs/iter, matching the runtime sites above.

## Captured profile output

Static findings are the same 15 runtime/std findings for every goal; the full representative list from `profile_goal_money_add` is:

```
FINDINGS (15 total, 31 objects)
 1. LoopTrap l___blood_trap_common count=22: surviving trap/bounds_check call in machine code (22)
    fix: slice src[start..end] once before loop or add requires bound
 2. LoopTrap std.rt.arena_grow (std/rt/arena.blood) count=15: __blood_trap_integer_overflow (bir_checked=0)
    fix: slice src[start..end] once before loop or add requires bound
 3. LoopTrap std.rt.ffi_cstr_retire_slot (std/rt/cstr.blood) count=10: __blood_trap_integer_overflow (bir_checked=2)
    fix: slice src[start..end] once before loop or add requires bound
 4. LoopTrap std.rt.rt_lossy_decode (std/rt/args.blood) count=10: __blood_trap_bounds (bir_checked=8)
    fix: slice src[start..end] once before loop or add requires bound
  ... (+11 more; pass --json for full list)
```

### `profile_goal_money_add`

```sh
blood --db /tmp/wg-W2-db profile weregild.bench.profile_goal_money_add --alloc --runs 1 --warmup 0
```
```
profile weregild.bench.profile_goal_money_add  cpu=apple-arm64  mode=hybrid  def=2b312cda  std=default (ok)
run (med of 1): wall 212.77ms  instrumentation rss 1.4MiB  text 65.6KiB  stripped 114.7KiB  load 62.31/10
stalls & mem: fe n/a  be n/a  stlf n/a  allocs 0  buf-copies 0  regime=UNKNOWN
STATIC FUNCTIONS (top 2 of 15, objdump=/opt/homebrew/opt/llvm/bin/llvm-objdump)
  1008B  vec=1B  frame=0B  spills=0  traps=15  std.rt.arena_grow
FINDINGS (15 total, 31 objects)
ALLOC: allocs 0  bytes 0B  buf-copies 0  runtime-sites=0  static-relocs=15
```

### `profile_goal_money_mul`

```sh
blood --db /tmp/wg-W2-db profile weregild.bench.profile_goal_money_mul --alloc --runs 1 --warmup 0
```
```
profile weregild.bench.profile_goal_money_mul  cpu=apple-arm64  mode=hybrid  def=e20e1d12  std=default (ok)
run (med of 1): wall 240.51ms  instrumentation rss 1.4MiB  text 65.6KiB  stripped 114.7KiB  load 59.63/10
stalls & mem: fe n/a  be n/a  stlf n/a  allocs 0  buf-copies 0  regime=UNKNOWN
STATIC FUNCTIONS (top 2 of 15, objdump=/opt/homebrew/opt/llvm/bin/llvm-objdump)
  1008B  vec=1B  frame=0B  spills=0  traps=15  std.rt.arena_grow
FINDINGS (15 total, 31 objects)
ALLOC: allocs 0  bytes 0B  buf-copies 0  runtime-sites=0  static-relocs=15
```

### `profile_goal_money_div`

```sh
blood --db /tmp/wg-W2-db profile weregild.bench.profile_goal_money_div --alloc --runs 1 --warmup 0
```
```
profile weregild.bench.profile_goal_money_div  cpu=apple-arm64  mode=hybrid  def=5b963fa2  std=default (ok)
run (med of 1): wall 240.33ms  instrumentation rss 1.4MiB  text 65.6KiB  stripped 114.7KiB  load 60.35/10
stalls & mem: fe n/a  be n/a  stlf n/a  allocs 0  buf-copies 0  regime=UNKNOWN
STATIC FUNCTIONS (top 2 of 15, objdump=/opt/homebrew/opt/llvm/bin/llvm-objdump)
  1008B  vec=1B  frame=0B  spills=0  traps=15  std.rt.arena_grow
FINDINGS (15 total, 31 objects)
ALLOC: allocs 0  bytes 0B  buf-copies 0  runtime-sites=0  static-relocs=15
```

### `profile_goal_tax_on`

```sh
blood --db /tmp/wg-W2-db profile weregild.bench.profile_goal_tax_on --alloc --runs 1 --warmup 0
```
```
profile weregild.bench.profile_goal_tax_on  cpu=apple-arm64  mode=hybrid  def=2f08ab34  std=default (ok)
run (med of 1): wall 237.55ms  instrumentation rss 1.4MiB  text 65.6KiB  stripped 114.7KiB  load 60.10/10
stalls & mem: fe n/a  be n/a  stlf n/a  allocs 0  buf-copies 0  regime=UNKNOWN
STATIC FUNCTIONS (top 2 of 15, objdump=/opt/homebrew/opt/llvm/bin/llvm-objdump)
  1008B  vec=1B  frame=0B  spills=0  traps=15  std.rt.arena_grow
FINDINGS (15 total, 31 objects)
ALLOC: allocs 0  bytes 0B  buf-copies 0  runtime-sites=0  static-relocs=15
```

### `profile_goal_tax_breakdown`

```sh
blood --db /tmp/wg-W2-db profile weregild.bench.profile_goal_tax_breakdown --alloc --runs 1 --warmup 0
```
```
profile weregild.bench.profile_goal_tax_breakdown  cpu=apple-arm64  mode=hybrid  def=27078f6b  std=default (ok)
run (med of 1): wall 659.21ms  instrumentation rss 1.4MiB  text 73.6KiB  stripped 130.9KiB  load 59.02/10
stalls & mem: fe n/a  be n/a  stlf n/a  allocs 0  buf-copies 0  regime=UNKNOWN
STATIC FUNCTIONS (top 2 of 15, objdump=/opt/homebrew/opt/llvm/bin/llvm-objdump)
  1008B  vec=1B  frame=0B  spills=0  traps=15  std.rt.arena_grow
FINDINGS (15 total, 31 objects)
ALLOC: allocs 0  bytes 0B  buf-copies 0  runtime-sites=0  static-relocs=15
```

### `profile_goal_invoice_totals`

```sh
blood --db /tmp/wg-W2-db profile weregild.bench.profile_goal_invoice_totals --alloc --runs 1 --warmup 0
```
```
profile weregild.bench.profile_goal_invoice_totals  cpu=apple-arm64  mode=hybrid  def=562efa4c  std=default (ok)
run (med of 1): wall 227.27ms  instrumentation rss 1.4MiB  text 106.0KiB  stripped 163.3KiB  load 56.50/10
stalls & mem: fe n/a  be n/a  stlf n/a  allocs 28  buf-copies 19  regime=UNKNOWN
STATIC FUNCTIONS (top 2 of 15, objdump=/opt/homebrew/opt/llvm/bin/llvm-objdump)
  1008B  vec=1B  frame=0B  spills=0  traps=15  std.rt.arena_grow
FINDINGS (15 total, 31 objects)
ALLOC: allocs 28  bytes 20.1KiB (734.9 B/alloc)  buf-copies 19  runtime-sites=2  static-relocs=15
RUNTIME ALLOC SITES (2):
  14.0KiB  19x  elem=64B  clone<Buf_LineItem_EUR> (/Users/adm/Documents/Repos/weregild/weregild/invoice.blood:145)  <- weregild.invoice.Invoice.add_line
  6.1KiB  9x  elem=64B  std.Vec.push (std/vec.blood:240)  <- weregild.invoice.Invoice.add_line
```

### `profile_goal_proration`

```sh
blood --db /tmp/wg-W2-db profile weregild.bench.profile_goal_proration --alloc --runs 1 --warmup 0
```
```
profile weregild.bench.profile_goal_proration  cpu=apple-arm64  mode=hybrid  def=25a0767d  std=default (ok)
run (med of 1): wall 268.35ms  instrumentation rss 1.4MiB  text 94.3KiB  stripped 147.1KiB  load 52.69/10
stalls & mem: fe n/a  be n/a  stlf n/a  allocs 0  buf-copies 0  regime=UNKNOWN
STATIC FUNCTIONS (top 2 of 15, objdump=/opt/homebrew/opt/llvm/bin/llvm-objdump)
  1008B  vec=1B  frame=0B  spills=0  traps=15  std.rt.arena_grow
FINDINGS (15 total, 32 objects)
ALLOC: allocs 0  bytes 0B  buf-copies 0  runtime-sites=0  static-relocs=15
```

### `profile_goal_vat_rule_for`

```sh
blood --db /tmp/wg-W2-db profile weregild.bench.profile_goal_vat_rule_for --alloc --runs 1 --warmup 0
```
```
profile weregild.bench.profile_goal_vat_rule_for  cpu=apple-arm64  mode=hybrid  def=c66f371c  std=default (ok)
run (med of 1): wall 235.48ms  instrumentation rss 1.4MiB  text 66.4KiB  stripped 114.7KiB  load 53.09/10
stalls & mem: fe n/a  be n/a  stlf n/a  allocs 0  buf-copies 0  regime=UNKNOWN
STATIC FUNCTIONS (top 2 of 15, objdump=/opt/homebrew/opt/llvm/bin/llvm-objdump)
  1008B  vec=1B  frame=0B  spills=0  traps=15  std.rt.arena_grow
FINDINGS (15 total, 31 objects)
ALLOC: allocs 0  bytes 0B  buf-copies 0  runtime-sites=0  static-relocs=15
```

### `profile_goal_fx_convert`

```sh
blood --db /tmp/wg-W2-db profile weregild.bench.profile_goal_fx_convert --alloc --runs 1 --warmup 0
```
```
profile weregild.bench.profile_goal_fx_convert  cpu=apple-arm64  mode=hybrid  def=51e31885  std=default (ok)
run (med of 1): wall 234.24ms  instrumentation rss 1.4MiB  text 76.2KiB  stripped 130.9KiB  load 52.11/10
stalls & mem: fe n/a  be n/a  stlf n/a  allocs 0  buf-copies 0  regime=UNKNOWN
STATIC FUNCTIONS (top 2 of 15, objdump=/opt/homebrew/opt/llvm/bin/llvm-objdump)
  1008B  vec=1B  frame=0B  spills=0  traps=15  std.rt.arena_grow
FINDINGS (15 total, 31 objects)
ALLOC: allocs 0  bytes 0B  buf-copies 0  runtime-sites=0  static-relocs=15
```

### `profile_goal_wire_encode`

```sh
blood --db /tmp/wg-W2-db profile weregild.bench.profile_goal_wire_encode --alloc --runs 1 --warmup 0
```
```
profile weregild.bench.profile_goal_wire_encode  cpu=apple-arm64  mode=hybrid  def=ae132eec  std=default (ok)
run (med of 1): wall 237.39ms  instrumentation rss 1.4MiB  text 122.4KiB  stripped 179.6KiB  load 52.52/10
stalls & mem: fe n/a  be n/a  stlf n/a  allocs 228  buf-copies 19  regime=UNKNOWN
STATIC FUNCTIONS (top 2 of 15, objdump=/opt/homebrew/opt/llvm/bin/llvm-objdump)
  1008B  vec=1B  frame=0B  spills=0  traps=15  std.rt.arena_grow
FINDINGS (15 total, 33 objects)
ALLOC: allocs 228  bytes 531.3KiB (2386.3 B/alloc)  buf-copies 19  runtime-sites=4  static-relocs=15
RUNTIME ALLOC SITES (4):
  300.8KiB  100x  elem=104B  weregild:weregild.wire.encode_invoice (weregild/wire.blood:247)  <- weregild.wire.encode_invoice
  210.4KiB  100x  elem=1B  std.json.encode (std/json.blood:1159)  <- weregild.wire.encode_invoice
  14.0KiB  19x  elem=64B  clone<Buf_LineItem_EUR> (/Users/adm/Documents/Repos/weregild/weregild/invoice.blood:145)  <- weregild.invoice.Invoice.add_line
  6.1KiB  9x  elem=64B  std.Vec.push (std/vec.blood:240)  <- weregild.invoice.Invoice.add_line
```

### `profile_goal_pdf_render`

```sh
blood --db /tmp/wg-W2-db profile weregild.bench.profile_goal_pdf_render --alloc --runs 1 --warmup 0
```
```
profile weregild.bench.profile_goal_pdf_render  cpu=apple-arm64  mode=hybrid  def=ddfec4fe  std=default (ok)
run (med of 1): wall 236.99ms  instrumentation rss 1.5MiB  text 126.7KiB  stripped 179.5KiB  load 57.06/10
stalls & mem: fe n/a  be n/a  stlf n/a  allocs 7.7K  buf-copies 0  regime=UNKNOWN
STATIC FUNCTIONS (top 2 of 15, objdump=/opt/homebrew/opt/llvm/bin/llvm-objdump)
  1008B  vec=1B  frame=0B  spills=0  traps=15  std.rt.arena_grow
FINDINGS (15 total, 34 objects)
ALLOC: allocs 7.7K  bytes 1.5MiB (204.0 B/alloc)  buf-copies 0  runtime-sites=10  static-relocs=15
RUNTIME ALLOC SITES (10):
  781.3KiB  800x  elem=1B  std.bytes_reserve_slow (std/bytes.blood:866)  <- std.push_str_slow
  274.2KiB  3900x  elem=1B  std.push_byte_slow (std/bytes.blood:834)
  200.8KiB  100x  elem=1B  std.bytes.to_str (std/bytes.blood:2253)  <- std.bytes.Bytes.to_str  [via weregild.pdf.render_page]
  125.0KiB  2000x  elem=1B  std.bytes.to_str (std/bytes.blood:2253)  <- std.bytes.Bytes.to_str  [via weregild.pdf.escape_pdf_text]
  100.8KiB  100x  elem=1B  std.bytes.Bytes.grow (std/bytes.blood:198)  <- std.bytes.Bytes.reserve
  28.1KiB  400x  elem=1B  std.bytes.Bytes.grow (std/bytes.blood:198)
  14.1KiB  200x  elem=1B  std.bytes_reserve_slow (std/bytes.blood:866)
  6.3KiB  100x  elem=8B  weregild.pdf:weregild.pdf.build_pages (weregild.pdf/write.blood:97)  <- weregild.pdf_weregild.pdf.build_pages
  3.1KiB  100x  elem=24B  weregild.pdf:weregild.pdf.layout_invoice (weregild.pdf/layout.blood:225)  <- weregild.pdf.layout_invoice
  1.4KiB  4x  elem=24B  weregild.bench:weregild.bench.profile_goal_pdf_render (weregild.bench/budget_tests.blood:828)  <- weregild.bench_weregild.bench.profile_goal_pdf_render
```
