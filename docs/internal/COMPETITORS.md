<!-- INTERNAL: competition analysis, excluded from the public docs site. -->

# weregild — competitor comparison (blood-money, GAIAP)

Read date: 2026-12-28. Both competitors were shallow-cloned outside this repository into
`~/.capy/work/wg-competitors/` (never committed here) and read at the source level. All
numbers below come from this machine (arm64 Mac mini, Blood 0.0.25, `-O3`) and from the
commands shown; nothing is copied from a competitor's own README.

## Competitors at a glance

| | weregild | blood-money | GAIAP |
|---|---|---|---|
| What it is | billing/invoicing library (money, VAT, invoices, proration, usage, FX, PDF, store) | double-entry ledger CLI over a plain-text journal | draft accounting standard for SpaceMolt factions (draft 0.3) with proofs and a report engine |
| Code here | 15,507 lines in `weregild/*.blood`, 10 workspace members | 17,666 lines in `src/*.blood`, 4,942 lines in `tests/*.blood` (single package, entry `money.main`) | 3,550 lines of Rattle (`.rt`) across 8 crates + 48 AnTT spec files + Python oracle tests |
| Toolchain | Blood 0.0.25, builds and runs here | Blood 0.0.25, `blood build` → `money` succeeds here | Rattle/AnTT checker; `blood/compiler.sh` pins Blood 0.0.19 for Linux x86_64, so not runnable here |
| Domain | invoices, VAT rates, tax breakdowns, proration, tiers, idempotency, numbering | personal/household ledger: accounts, envelopes (budgets), lots, prices, reports, SQL export, bank CSV import, reconcile, lock dates | faction jobs, ships, shares, cost pools, weekly statements |
| Money value | `Money<C>` = exact `decimal.Decimal` + currency type parameter; scale == currency minor units | `Num = Dec(i64, u8) \| Big(Box<Ratio>)` (small decimal, bigint rational fallback) | `Nat` in Rattle (unbounded) |
| Rounding | explicit `Rounding` per op, single rounding into minor units (`WER-06`) | half-even only (`Num.round`) | defined in the standard, proven in Rattle |
| Allocation | `Money.allocate` largest-remainder, penny exact (`WER-07`) | no split/allocation primitive | `tally` shares: proven for arbitrary-length lists |
| Assurance | 28 registered invariants; z3 SMT (25 files / 188 checks), reference model (`weregild.model`), fuzz (`coag`), gates (`G0` no-float, INV-id, API coverage, trap audit) | `tests/` laws, random, saves, pages, coverage, damage, mutate (property/regression style); no formal proofs | AnTT-checked Rattle proofs (arbitrary `n`), Python differential oracle, SHA-256 seal |
| CLI | `version`, `tax`, `fx`, `invoice` (aorte) | 20+ commands, JSON answers, per-error line number and hint, built-in agent guide | `gaiap report --brief`, HTML page |
| Persistence | atomic write (`WER-26`), audit chain + anchor (`WER-05`, `WER-28`) | plain-text journal edited in place, lock file next to it | journal + `digest` crate seal |

## Feature comparison

| Capability | weregild | blood-money | GAIAP |
|---|---|---|---|
| Typed currency separation | yes, compile time (`Money<C>`, `WER-03`) | no (runtime commodities by symbol) | no (integer credits) |
| VAT / tax rates, breakdowns | yes (EU-27 table, categories, OSS, `WER-11`) | no | no |
| Invoice lifecycle, numbering, idempotency | yes (`WER-01/02/04/22`) | no | no |
| Subscription proration, usage tiers | yes (`WER-12/23/24`) | no | no |
| Budgets / envelopes with rollover | no (out of domain) | yes (`envelopes`, `budget`, `forecast`) | no |
| Multi-commodity journal, lots, cost basis, gains | no | yes (`Comms`, `Lot`, `gains`, `cashflow`) | no |
| Bank CSV import, reconcile, lock dates | no | yes (`import`, `reconcile`, `lock`) | no |
| SQL over postings | no | yes (`sql` command) | no |
| PDF output | yes (from-scratch PDF 1.7, `WER-16`) | no | no |
| Locale money formatting | yes (glotte, `WER-21`) | grouping/comma per commodity | no |
| Amount text parsing | strict plain decimal, no silent rounding (`WER-08`) | comma/point-aware, validates thousands groups, refuses a bad entry whole | standard-defined |
| Machine-checked arithmetic proofs | z3 SMT, n = 2..4 for allocation, unbounded where the algebra allows | none | AnTT proofs over arbitrary-length lists |
| Fuzzing | `coag` campaign + tape property tests | `mutate`/`damage` test scripts | Python random/extreme differential |
| Benchmarks in-tree | `weregild.bench`, 47 benches, `slo.toml`, baseline compare | none in tree | none in tree |

## Benchmark: money layer vs blood-money `num.blood`

Method: the competitor's `num.blood` is package-private, so its benches are committed here
as `bench/competitor/blood-money_bench_marks.blood` and copied into a scratch clone
(`bench/competitor/compare.sh` does both steps) beside the weregild benches
(`weregild.bench/bench_money.blood`). Both sides run with
`blood bench … --samples 8 --warmup-ms 50 --min-ms 50`, interleaved three rounds. The
machine was shared (load average 70-90), so run-to-run medians move by 2-3x; both median
and minimum of the three rounds are given and differences under ~2x are a tie.

| Workload (same inputs both sides) | weregild median (min) | blood-money median (min) | Reading |
|---|---|---|---|
| Parse a plain amount `"1234.56"` | 46.9 ns (22.6) | 3.6 ns (0.25) | blood-money faster; its number is likely partially hoisted out of the timed loop |
| Add two 2-place amounts | 29.2 ns (14.9) | 20.3 ns (7.4) | blood-money ~1.5–2x faster (`Num.add` is a plain `i64` pair add; `Money.add` returns a checked failure) |
| Serial chain sum of 1,000 amounts (non-hoistable) | 72.9 µs (29.5) = 29–73 ns/add | 22.4 µs (19.9) = 20–22 ns/add | blood-money ~1.5x faster per dependent add |
| Multiply + round into 2 places (`19.99 × 3.500`) | 31.7 ns (28.8) | 2,104 ns (1,600) | **weregild 55–70x faster**: blood-money's `Num.round` drops into bigint `Ratio` arithmetic, weregild rounds once in the decimal core |
| Write amount text into a reused buffer | 135-213 ns (105) | 38.5 ns (22.2) | blood-money faster (`Num.write` formats an `i64` pair in place; `Money.write` goes through `Decimal.to_str`) |
| Format amount to an owned string | 43-245 ns across runs (42.3 min) | 180 ns (118) for write-to-fresh-buffer | inside the noise: treat as a tie |

Takeaway: the two money cores are within ~2x on plain add/parse; weregild is 55x+ faster on
the operation that matters for invoicing (price × quantity rounded once into minor units)
because blood-money's rounding path goes through bigint rationals. weregild's dependent-add
loop is ~1.5x slower because `Money.add` is a checked `fails` call.

## What weregild adopted from the competitors

1. **Canonical writer into a byte buffer** (`Money.write`, from blood-money's
   `Num.write(a, mut out, places, point, group)`): appends `"EUR 12.34"` to a
   `std.bytes.Bytes` without a concatenation, for report and PDF builders. New test
   `money write appends the canonical text and agrees with format` (WER-18, WER-08); API
   coverage now 163/163. A stack-buffer `Money.format` and a `wrap` scale fast path were
   tried and reverted: in a same-run A/B the format medians were 245 ns (stack) vs 279 ns
   (concat), inside the noise, and the stack version added 10 trap-audit sites.
2. **Non-hoistable chain-sum bench** (`bench_money_chain_sum_1000`) plus
   `bench_money_parse` and `bench_money_write`, so the comparison above is repeatable from
   this repo alone.
3. Considered and declined: locale comma/point amount parsing with thousands-group
   validation (blood-money `read_number`; glotte 0.9.1 exposes formatting but no number
   parser, and invoice amounts are machine-generated), budget envelopes / lock dates / CSV
   import / reconcile / `--json` / built-in guide (ledger-CLI surface, outside the invoicing
   library scope), and `Num.plain` canonical keys (weregild amounts already have a fixed
   scale).

## What the comparison says about weregild's gaps

- **Arbitrary-`n` proofs**: GAIAP proves its share-allocation conservation in Rattle/AnTT for
  lists of any length. weregild's `WER-07` is z3 SMT for n = 2, 3, 4 plus exhaustive small
  domains; arbitrary `n` is not proven in SMT. This is the sharpest assurance gap found.
- **Amount text parsing strictness**: blood-money refuses thousands-group errors explicitly
  (`Incorrect marks between thousands`); weregild's `Money.parse` rejects the whole grouped
  text outright, which is safe but less forgiving for human input.
- **Multi-commodity ledgers and budgets** are real blood-money features with no weregild
  equivalent; they are outside the invoicing domain rather than missing.

## Reproduce

```sh
export PATH="$HOME/.blood/bin:$PATH"
# weregild side (from this repo)
blood bench weregild.bench -k money_ --samples 8 --warmup-ms 50 --min-ms 50
# competitor side (scratch copy of the clone, never in this repo)
bash bench/competitor/compare.sh 3          # 3 interleaved rounds, writes bench/competitor/rounds.txt
# or by hand:
cd ~/.capy/work/wg-competitors/bm-bench && blood bench -k bench_bm_ --samples 8 --warmup-ms 50 --min-ms 50
# GAIAP: Rattle/AnTT only, no Blood 0.0.25 build; read crates/*/specs/*.antt and STANDARD.md
```
