# weregild — fuzzing, property tests and coag campaigns

Weregild has two deterministic fuzzing layers:

1. **In-package property suite** — `weregild/fuzz_tests.blood` (plus the three wire
   round-trip tape tests in `weregild/wire_tests.blood`), using Blood 0.0.25's built-in tape
   fuzzer (`std.Tape`). This lives in the pure library package (`caps: []`).
2. **Coag campaign edge** — `weregild.fuzz`, a workspace member (`caps: [.Clock, .Env, .Fs,
   .Scheduler, .Stdio]`, plus the coag dep caps) implementing
   `coag.campaign.Target` over the money/tax/allocation invariants and writing JSON
   evidence plus a ledger under a caller-supplied work directory.

Every input is drawn from a seeded deterministic tape or coag campaign; no wall clock,
network, or unseeded randomness drives a weregild assertion. The library package stays
pure.

## 1. In-package tape property suite

### How the facility works

Tape tests take the shape:

```blood
test "fuzz <name>" (seed: u64, mut t: std.Tape) { ... }
```

- Plain `blood test` runs the tape test on seeds `0..7`.
- `--fuzz N` searches `N` candidates per tape target (the corpus is minimised and coverage
  is collected through the 64 KiB edge map); `--fuzz Ns` runs each tape target for `N`
  seconds instead.
- A failure prints a `bt1_` token; `--replay <token>` replays it, and the shrinker tries to
  reduce the failing draw sequence to a minimal witness.
- Drawing helpers used here: `t.pick(n)`, `t.uint_span(lo, hi)`, `t.int_span(lo, hi)`,
  `t.ascii(max)`, and `t.utf8(max)`.
- Tests run on the VM engine, which is where tape parameters and shrinking are supported.

The suite uses only the public `weregild` API and exact decimal arithmetic; no binary float
appears in the test file either.

### Properties checked

| Test (`weregild/fuzz_tests.blood`) | API under test | Property |
|---|---|---|
| `fuzz money parse round-trips or fails cleanly` | `Money.parse`, `Money.format`, `Money.exact_eq` for EUR/JPY/KWD | Any string either fails with one of the declared errors (`std.Malformed`, `std.Overflow`, `decimal.InvalidScale`, `decimal.Inexact`) or parses to a `Money` whose `format` body (currency prefix stripped) re-parses to an exactly equal value. Inputs mix hard-coded edge strings, random ASCII/UTF-8, and generated signed/decimal/exponent-like text. |
| `fuzz money add sub round trip` | `Money.add`, `Money.sub` | For random minor amounts in ±5,000,000,000: `(a + b) - b` and `(a - b) + b` both equal `a` exactly. |
| `fuzz allocate shares sum to total for arbitrary weights` | `Money.allocate`, `Money.sum` | For random 1–8 weights (first positive, zeros allowed) and totals 0–10,000,000 cents: `Money.sum(shares)` equals the original total and no share is negative. |
| `fuzz tax_on net plus tax equals gross` | `tax.breakdown`, `tax.tax_on`, `Money.add` | For random amounts ±10,000,000 cents, VAT rates 0–4000 bps, all seven `decimal.Rounding` modes: `gross == net + tax`, `breakdown.tax == tax_on(net)`, and the net is preserved. |
| `fuzz invoice total equals sum of line gross` | `Invoice.totals`, `LineItem.net/tax/gross` | For random 0–6 lines (quantity at 3-decimal scale, price ±100,000,000 cents, VAT 0–4000 bps): the recomputed `totals.total` equals the sum of per-line gross, `subtotal` equals the sum of nets, and `tax` equals the sum of taxes. |
| `fuzz proration monotonic bounds` | `proration.prorate` | For 0 ≤ kept_days ≤ total_days ≤ 400, amounts 0–10,000,000 cents, and every rounding mode: `0 <= prorate <= amount` and `prorate(kept) <= prorate(kept + 1)` (clamped at `total_days`). |
| `fuzz usage ingest idempotence` | `UsageLedger.ingest`, `UsageLedger.total` | Ingesting the same event twice yields `Accepted` then `Duplicate` and leaves the exact total unchanged. |
| `fuzz audit chain verifies after arbitrary payload sequences` | `AuditLog.append`, `AuditLog.verify`, `verify_chain`, `AuditLog.head/root` | After each append of arbitrary empty/ASCII/UTF-8 payloads the chain still verifies, sequence numbers and previous-hash links hold, entries/payloads pass `verify_chain`, and the head/root match the entries. |

Wire codecs add three more tape tests in `weregild/wire_tests.blood`:

| Test (`weregild/wire_tests.blood`) | Property |
|---|---|
| `fuzz wire money encode decode round-trip` | `decode_money(encode_money(m))` is exactly `m` for random minor amounts across EUR/JPY/KWD. |
| `fuzz wire invoice and line item encode decode round-trip` | Random invoices (0–5 lines, arbitrary descriptions/quantities/bps) round-trip description, quantity, vat_bps and unit price. |
| `fuzz wire usage event encode decode round-trip` | Random usage events round-trip id, metric, quantity and timestamp. |

### Commands

From the repository root (isolated store per lane):

```sh
export PATH="$HOME/.blood/bin:$PATH"

# default seeds 0..7 for the property suite
blood --db /tmp/wg-N5-db test weregild/fuzz_tests.blood

# coverage-guided campaign, N candidates or Ns seconds per target
blood --db /tmp/wg-N5-db test weregild/fuzz_tests.blood --fuzz 60
blood --db /tmp/wg-N5-db test weregild/fuzz_tests.blood --fuzz 30s

# pin a seed, or replay/shrink a failing token
blood --db /tmp/wg-N5-db test weregild/fuzz_tests.blood --seed 7
blood --db /tmp/wg-N5-db test weregild/fuzz_tests.blood --replay <bt1_token>

# whole-package finish checks
blood --db /tmp/wg-N5-db check weregild
blood --db /tmp/wg-N5-db lint weregild
blood --db /tmp/wg-N5-db test weregild
blood --db /tmp/wg-N5-db run weregild.gates.main -- weregild
```

### Latest result (2026-12-28)

- Default run: 8/8 tape tests pass in `weregild/fuzz_tests.blood` (8 cases each) plus 3/3
  wire tape tests in `weregild/wire_tests.blood`.
- `--fuzz 60`: 8/8 pass, 60 cases each (edge counts 82–667, corpus 1–19 per target).
- `--fuzz 30s`: 8/8 pass; per-target cases:
  - allocate 799 (corpus 37, edges 371)
  - audit chain 190 (corpus 11, edges 288)
  - invoice total 2909 (corpus 39, edges 262)
  - add/sub round trip 949 (corpus 16, edges 82)
  - parse round trip 304 (corpus 31, edges 703)
  - proration bounds 362 (corpus 13, edges 221)
  - tax consistency 787 (corpus 21, edges 212)
  - usage idempotence 3327 (corpus 1, edges 127)
  - 9,627 cases total, 0 failures, 0 milestones, 0 rejected.
- `blood test weregild` covers the whole library package; the workspace total at the
  WAVE 10 docs sync is 496 tests (all members), 0 failures, and the INV-id gate reports
  `INV-id gate: OK (496 tests scanned)` with 0 missing (`proof/INV_MAP.md` is the last
  checked-in map snapshot, regenerated with `--inv-map --map`).
- Whole-package checks at the same snapshot: `blood check` ok (9 members), `blood lint`
  `ok: 0 lint findings`, `weregild.gates.main -- weregild` -> `G0 no-float: OK (43 files
  scanned)`, and `weregild.gates.main -- --api-coverage weregild` -> `API coverage gate:
  OK (148/148 public functions mapped, 148 entries, 0 uncovered, 0 stale)`.
- Lint of the property file: `blood --db /tmp/wg-N5-db lint weregild/fuzz_tests.blood` ->
  0 findings.
- No counterexamples were found by the property suite; no source bugs were fixed in this
  lane.

## 2. Coag campaign edge (`weregild.fuzz`)

`weregild.fuzz` implements `coag.campaign.Target` over weregild invariants (the package is
pinned in `workspace.blood` / `package.lock`). Nine targets are defined:

| Target | Name | INV | Property |
|---|---|---|---|
| `MoneyParseTarget` | `wer-08-parse` | WER-08 / WER-06 | Accepted parse re-parses to the same value for EUR/JPY/KWD; declared failures are accepted outcomes. |
| `MoneyAddTarget` | `wer-06-add-sub` | WER-09 / WER-06 | `(a + b) - b == a` and `(a - b) + b == a` exactly. |
| `AllocateTarget` | `wer-07-allocate` | WER-07 | Allocate shares sum exactly to the total and no share is negative. |
| `TaxTarget` | `wer-11-tax` | WER-11 | `breakdown.gross == net + tax`, `breakdown.tax == tax_on(net)`, net preserved. |
| `WireRoundTripTarget` | `wer-15-wire` | WER-15 | Decoding an encoded invoice and re-encoding it produces the identical canonical JSON. |
| `InvoiceTotalsTarget` | `wer-01-invoice-totals` | WER-01 / WER-19 | For 0–4 drawn lines in EUR/JPY/KWD: `totals.subtotal == sum(line net)`, `totals.tax == sum(line tax)`, `totals.total == sum(line gross)`, `line gross == net + tax`, and `totals.total == subtotal + tax`. |
| `MoneyWireTarget` | `wer-15-money-wire` | WER-15 | Money and invoice encode/decode round-trips with arbitrary tape strings for descriptions and invoice number: accepted money re-encodes identically, arbitrary JSON text either fails cleanly or decodes and re-encodes stably, and decoded invoices re-encode identically with equal totals. |
| `WireDecodeTarget` | `wer-15-wire-decode` | WER-15 / WER-17 | Arbitrary tape-built strings (mixed ASCII digits, quotes, braces, brackets, colons, backslashes, control bytes, unicode-ish bytes, plus small JSON skeletons) are passed to `decode_money`, `decode_usage_event` or `decode_invoice` by tape choice. A declared failure passes; an `Ok` result must satisfy the public postconditions: money currency and minor-unit scale match the marker, usage event id/metric are non-empty and quantity positive, invoice currency and every unit-price scale match, and re-encoding round-trips exactly. Internal invariant violations fail with `wire_decode_money`, `wire_decode_usage` or `wire_decode_invoice`. |
| `PdfTarget` | `wer-16-pdf` | WER-16 | A rendered invoice starts with `%PDF-1.7`, ends with `%%EOF`, contains `xref`, is byte-deterministic, and reports `Page 1 of <expected_pages>`. |

A `StoreParseTarget` is intentionally not defined: every `weregild.store` loader
(`load_invoice`, `load_events`, `load_audit`, ...) needs `std.sys.Fs`, while a coag
`Target.run` has no filesystem capability, so arbitrary-bytes store parsing is covered by
the deterministic store suites instead.

Each target draws its input from `std.Tape`, reports edge buckets from the input shape, and
calls `coag.campaign.Coverage.fail` with a `verify.FailureId` in suite `weregild.fuzz`
when an invariant is violated; otherwise it returns `Coverage.hit(edges)`.

`main` runs all nine targets with one campaign per target and prints the summary JSON.
Arguments are `seed execs_per_target workers work_dir out_json`; defaults are
`20261228 512 2 /tmp/wg-fuzz-work /tmp/wg-fuzz-evidence.json`. Use a fresh work directory
for a clean corpus store (the ledger is appended under `work_dir/ledger.jsonl`).

Exact command used for the saved soak campaign (lane B1, two seeds, fresh work directory per seed):

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood --db /tmp/wg-B1-db check weregild.fuzz
blood --db /tmp/wg-B1-db test weregild.fuzz
blood --db /tmp/wg-B1-db build weregild.fuzz.main -o /tmp/wg-B1-fuzz

rm -rf /tmp/wg-B1-soak-20261228 /tmp/wg-B1-soak-20261229
/tmp/wg-B1-fuzz 20261228 16384 2 /tmp/wg-B1-soak-20261228 /tmp/wg-B1-evidence-20261228.json
/tmp/wg-B1-fuzz 20261229 16384 2 /tmp/wg-B1-soak-20261229 /tmp/wg-B1-evidence-20261229.json
```

`proof/coag_campaign.json` keeps the `weregild-fuzz/1` top-level schema and records the
latest run (seed `20261229`, 16,384 execs per target) in its top-level fields; the `soak`
object (`weregild-fuzz-soak/1`) carries both runs in full (`seeds`, `runs` per target,
`totals`).

### Latest saved soak numbers (from `proof/coag_campaign.json` -> `soak`)

Two seeds (`20261228`, `20261229`), 16,384 execs per target, 2 workers each, nine targets
per seed: **147,456 execs per seed, 294,912 execs total, 0 failures, 0 rejected, 0
replayed, 0 drifts, no witness token / `bt1_` token**. Fresh work directories
(`/tmp/wg-B1-soak-<seed>`, `corpus_before = 0`), each with a 9-line `ledger.jsonl`.

| Target | INV | execs/seed | failures (both seeds) | edges 1228 | edges 1229 | corpus 1228 / 1229 | exec/s 1228 / 1229 |
|---|---|---:|---:|---:|---:|---|---|
| `wer-08-parse` | WER-08/WER-06 | 16384 | 0 | 3802 | 3920 | 256 / 256 | 54,683 / 33,055 |
| `wer-06-add-sub` | WER-09/WER-06 | 16384 | 0 | 11231 | 6765 | 256 / 256 | 8,843 / 15,669 |
| `wer-07-allocate` | WER-07 | 16384 | 0 | 1173 | 1204 | 256 / 256 | 11,642 / 15,102 |
| `wer-11-tax` | WER-11 | 16384 | 0 | 7527 | 6219 | 256 / 256 | 10,534 / 18,008 |
| `wer-15-wire` | WER-15 | 16384 | 0 | 15285 | 10347 | 256 / 256 | 152,007 / 273,110 |
| `wer-01-invoice-totals` | WER-01/WER-19 | 16384 | 0 | 9485 | 9447 | 256 / 256 | 279,015 / 230,951 |
| `wer-15-money-wire` | WER-15 | 16384 | 0 | 16545 | 16261 | 256 / 256 | 201,693 / 153,530 |
| `wer-15-wire-decode` | WER-15/WER-17 | 16384 | 0 | 6581 | 3238 | 256 / 256 | 135,356 / 348,756 |
| `wer-16-pdf` | WER-16 | 16384 | 0 | 59 | 48 | 36 / 30 | 37,773 / 100,354 |
| **Totals** | | **147456** | **0** | **71688** | **57449** | **2084 / 2078** | |

Seed totals: `20261228` = 147,456 execs, 71,688 novel edges, 2,084 corpus entries;
`20261229` = 147,456 execs, 57,449 novel edges, 2,078 corpus entries. Combined soak
totals: 294,912 execs, 129,137 novel edges, 4,162 corpus entries, 0 failures, all nine
targets `verdict: Sampled` on both seeds. Exec/s varies with concurrent machine load, as
in the earlier campaign.

Exact command used for the previous saved campaign (lane Z3, fresh work directory):

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood --db /tmp/wg-Z3-db check weregild.fuzz
blood --db /tmp/wg-Z3-db lint weregild.fuzz
blood --db /tmp/wg-Z3-db test weregild.fuzz
blood --db /tmp/wg-Z3-db build weregild.fuzz.main -o /tmp/wg-Z3-fuzz

rm -rf /tmp/wg-Z3-fuzz-work /tmp/wg-Z3-evidence.json
/tmp/wg-Z3-fuzz 20261228 4096 2 /tmp/wg-Z3-fuzz-work /tmp/wg-Z3-evidence.json
```

### Previous campaign numbers (lane Z3, superseded by the B1 soak above)

Seed `20261228`, 4096 execs per target, 2 workers, nine targets / 36,864 execs total;
corpus + ledger in `/tmp/wg-Z3-fuzz-work` (fresh directory, `corpus_before = 0`):

| Target | INV | execs | failures | edges | corpus | exec/s | verdict |
|---|---|---:|---:|---:|---:|---:|---|
| `wer-08-parse` | WER-08/WER-06 | 4096 | 0 | 2575 | 256 | 155,908 | Sampled |
| `wer-06-add-sub` | WER-09/WER-06 | 4096 | 0 | 3092 | 256 | 2,707 | Sampled |
| `wer-07-allocate` | WER-07 | 4096 | 0 | 672 | 256 | 3,803 | Sampled |
| `wer-11-tax` | WER-11 | 4096 | 0 | 2181 | 256 | 3,297 | Sampled |
| `wer-15-wire` | WER-15 | 4096 | 0 | 9738 | 256 | 219,586 | Sampled |
| `wer-01-invoice-totals` | WER-01/WER-19 | 4096 | 0 | 6232 | 256 | 25,869 | Sampled |
| `wer-15-money-wire` | WER-15 | 4096 | 0 | 8506 | 256 | 151,943 | Sampled |
| `wer-15-wire-decode` | WER-15/WER-17 | 4096 | 0 | 4074 | 256 | 81,704 | Sampled |
| `wer-16-pdf` | WER-16 | 4096 | 0 | 59 | 36 | 83,642 | Sampled |

Totals: 36,864 cases, 0 failures, 0 replayed witnesses, 0 drifts; no witness token
(shrink/report not needed). These Z3 numbers are kept here for history; the live
`proof/coag_campaign.json` now holds the B1 two-seed soak above.

`blood --db /tmp/wg-Z3-db test weregild.fuzz` -> `ok listed=0 picked=9 executed=9
passed=9 failed=0 skipped=0 refused=0` (nine deterministic target regression tests,
`weregild.fuzz/targets_tests.blood`, 16 fresh tape seeds each, citing
WER-01/06/07/08/09/11/15/16/17/19; the three latest tests also run each seed twice and
compare closure edge counts for determinism). `check` -> ok; `lint` -> 0 findings.

The earlier saved campaign (seed `20261228`, 2048 execs per target, 2 workers / 12,288
execs over the six original targets) was superseded by the Z3 run; it also had 0 failures.
`wer-15-money-wire` exec/s differs from its peers because each case parses, encodes and
decodes arbitrary tape strings; absolute rates also move with concurrent machine load.

This is the T4 justified residue in `inv.toml`: the campaign and property suites are a
seeded regression net, while the B-tier evidence for the same invariants is the T2
differential against `weregild.model` (`weregild.model/model_tests.blood`) and the T1
contracts listed in `docs/CONTRACTS.md`.

## 3. Coag smoke check (external example, historical)

Coag 0.1.0 was built from `~/Documents/repos/coag` and its built-in campaign was run as a
smoke check:

```sh
cd ~/Documents/repos/coag
export PATH="$HOME/.blood/bin:$PATH"
blood --db /tmp/wg-H6-coag-db load .
blood --db /tmp/wg-H6-coag-db build coag.cli.main -o /tmp/coag

mkdir -p /tmp/wg-H6-coag-run && cd /tmp/wg-H6-coag-run
/tmp/coag run --seed 3232301066 --execs 256 --workers 2 --ledger /tmp/wg-H6-coag-run/ledger.jsonl
```

Result: `coag-example` campaign, 256 execs, 2 workers, verdict `Violated` (the built-in
example's planted parser bug), 24 edges, 13 -> 12 corpus entries, 21 failures, witness token
`bt1_12_coag-example_7204577530465901098_365985663_1439981972` (446,673 exec/s). That is
reproducible from `~/Documents/repos/coag` and is separate from the weregild targets above.

## 4. Wave 9–10 deterministic edge suites (complements to tape/coag)

The tape suite and coag campaign are seeded searches (T4 residue, `inv.toml`). Waves 9–10
added fixed, deterministic edge suites that pin the same invariants at the boundaries the
fuzzers cannot reach by sampling:

| Suite | Tests | Focus | INV-ids |
|---|---:|---|---|
| `weregild/financial_edge_tests.blood` | 17 | half-cent/mill ties across seven rounding modes, multi-currency invoice totals, FX trips, credit notes, proration calendar edges | WER-01, WER-03, WER-06, WER-11, WER-12, WER-14, WER-17, WER-18, WER-24 |
| `weregild/adversarial_edge_tests.blood` | 14 | 96-bit `Decimal` boundary overflow, KWD<->JPY tie goldens, 1000-line invoice/wire, 1000-deep nesting, 1 MiB inputs, leap/400-year proration, `Money.write` buffer reuse and `Money.parse` digit/exponent/`-0.00`/Malformed boundaries | WER-01, WER-06, WER-08, WER-09, WER-12, WER-14, WER-15, WER-18 |
| `weregild.billing/billing_financial_tests.blood` | 4 | 50-line mixed VAT runs, reverse charge, credit lines, EUR/JPY rounding ties | WER-01, WER-06, WER-11, WER-18, WER-19 |
| `weregild.billing/billing_edge_tests.blood` | 1 | 200-line run totals, 7-page PDF, audit verify, byte-identical replay | WER-01, WER-16, WER-19 |
| `weregild.bench/store_scale_tests.blood` | 2 | 500-event ledger and 200-entry audit chain save/load under MemFs | WER-05, WER-13, WER-26 |

Separately, the machine-checked SMT proofs (`proof/smt/*.smt2`: 20 files / 134 obligations
at the W10 registry snapshot, 24 files / 178 on the current tree with the W11 T1 additions,
all `unsat` under Z3 `5.5.0 - 64 bit`) are the T3 evidence layer; see `docs/SMT_PROOFS.md`
and `proof/TIER_AUDIT.md`. They are unbounded integer proofs about encoded models, not a
replacement for the bounded differentials or the fuzz campaigns.

## 5. Reading the results

- `verdict: Sampled` means the campaign completed its budget without exhausting a model.
  It is evidence of sampled agreement, not an exhausted proof.
- A target failure is reported with a `verify.FailureId` and a witness token; re-run with
  the same seed and work dir to replay, or shrink the tape draw back to a minimal witness.
- The property suite and coag targets both use the same public API as production callers,
  and both fail on any mismatch with exact decimal semantics (never via float tolerance).

## 6. Wave 24 sanity soak (post-competitor-brief)

One seed (`20261230`), 4,096 execs per target, 2 workers per target, nine targets, a fresh
work directory (`/tmp/wg-W24-soak`), binary `/tmp/wg-W24-fuzz` built from the wave-23 tree
(`7014db2`):

```sh
blood --db /tmp/wg-w24-db build weregild.fuzz.main -o /tmp/wg-W24-fuzz
rm -rf /tmp/wg-W24-soak
/tmp/wg-W24-fuzz 20261230 4096 2 /tmp/wg-W24-soak /tmp/wg-W24-evidence.json
```

Totals: 36,864 execs, 0 failures, 0 rejected, 0 replayed, 0 drifts, 0 witness tokens,
corpus 256 per target (213 for `wer-15-money-wire`, 29 for `wer-16-pdf`). Wall clock 3m39s
on the shared Mac mini at load average 70–90 (user CPU 19s); the JSON evidence is
`/tmp/wg-W24-evidence.json` (not committed — the saved campaign of record remains
`proof/coag_campaign.json`). This is a re-confirmation run after the wave-22 `Money.write`
addition, not a new campaign of record.

## 7. Wave 25 wider soak (two fresh seeds, 16,384 execs per target)

Command (binary rebuilt from the wave-24 tree; fresh work directory and evidence file per
seed):

```sh
blood --db /tmp/wg-w25-db build weregild.fuzz.main -o /tmp/wg-W25-fuzz
rm -rf /tmp/wg-W25-soak-20261231 /tmp/wg-W25-soak-20261232
/tmp/wg-W25-fuzz 20261231 16384 2 /tmp/wg-W25-soak-20261231 /tmp/wg-W25-evidence-20261231.json
/tmp/wg-W25-fuzz 20261232 16384 2 /tmp/wg-W25-soak-20261232 /tmp/wg-W25-evidence-20261232.json
```

Totals: two seeds, 147,456 execs per seed, **294,912 execs, 0 failures, 0 rejected, 0
replayed, 0 drifts, no witness token**; corpus built fresh per seed (256 per target except
213 for `wer-15-money-wire` and 29 for `wer-16-pdf`). Wall clock 2m44s (seed 20261231) and
3m20s (seed 20261232) on the shared Mac mini (user CPU 24s each).

| Target | execs/seed | failures | novel edges 1231 / 1232 | exec/s 1231 / 1232 |
|---|---:|---:|---|---|
| `wer-08-parse` | 16384 | 0 | 1952 / 3494 | 4,588 / 9,850 |
| `wer-06-add-sub` | 16384 | 0 | 8049 / 5695 | 2,977 / 2,111 |
| `wer-07-allocate` | 16384 | 0 | 1072 / 1177 | 2,561 / 2,881 |
| `wer-11-tax` | 16384 | 0 | 7729 / 5067 | 2,163 / 2,318 |
| `wer-15-wire` | 16384 | 0 | 12750 / 14975 | 40,625 / 45,877 |
| `wer-01-invoice-totals` | 16384 | 0 | 12400 / 12531 | 247,532 / 32,589 |
| `wer-15-money-wire` | 16384 | 0 | 17552 / 17147 | 41,323 / 279,588 |
| `wer-15-wire-decode` | 16384 | 0 | 6346 / 5089 | 66,030 / 335,765 |
| `wer-16-pdf` | 16384 | 0 | 59 / 59 | 24,721 / 22,750 |

The evidence JSON files live in `/tmp` and are not committed; the saved campaign of record
remains `proof/coag_campaign.json`.

## 8. Wave 33 post-0.0.26 soak (two fresh seeds)

Seeds `20261233`, `20261234`, 16,384 execs per target, 2 workers per target, 9 targets, fresh
work dir per seed, binary rebuilt from the 0.0.26 tree:

```sh
blood --db /tmp/wg-w33-db build weregild.fuzz.main -o /tmp/wg-W33-fuzz
/tmp/wg-W33-fuzz 20261233 16384 2 /tmp/wg-W33-soak-20261233 /tmp/wg-W33-evidence-20261233.json
/tmp/wg-W33-fuzz 20261234 16384 2 /tmp/wg-W33-soak-20261234 /tmp/wg-W33-evidence-20261234.json
```

Totals: 147,456 execs per seed, **294,912 execs, 0 failures, 0 rejected, 0 replayed,
0 drifts, no witness token**. The evidence files live in `/tmp` (not committed); the saved
campaign of record remains `proof/coag_campaign.json`.

## 9. Wave 45 soak on the wave-44 tree

Seeds `20261235` and `20261236`, 16,384 execs per target, 2 workers per target, 9 targets, fresh
work dir per seed, binary rebuilt from the wave-44 tree:

```sh
blood --db /tmp/wg-w45-db build weregild.fuzz.main -o /tmp/wg-W45-fuzz
/tmp/wg-W45-fuzz 20261235 16384 2 /tmp/wg-W45-soak-a /tmp/wg-W45-ev-a.json
/tmp/wg-W45-fuzz 20261236 16384 2 /tmp/wg-W45-soak-b /tmp/wg-W45-ev-b.json
```

Totals: 147,456 execs per seed, **294,912 execs, 0 failures, 0 rejected, 0 replayed, 0 drifts,
no witness token**. The evidence files live in `/tmp` (not committed); the saved campaign of
record remains `proof/coag_campaign.json`.
