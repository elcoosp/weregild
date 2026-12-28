# weregild — fuzzing and property tests

Weregild's property suite lives in `weregild/fuzz_tests.blood` and runs on Blood 0.0.25's
built-in tape fuzzer (`std.Tape`). Every input is drawn from the test tape, so runs are
deterministic, replayable, and shrinkable; no wall clock, I/O, or unseeded randomness is
used and the library package stays pure (`caps: []`).

## How the facility works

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

## Properties checked

| Test (`weregild.fuzz ...`) | API under test | Property |
|---|---|---|
| `money parse round-trips or fails cleanly` | `Money.parse`, `Money.format`, `Money.exact_eq` for EUR/JPY/KWD | Any string either fails with one of the declared errors (`std.Malformed`, `std.Overflow`, `decimal.InvalidScale`, `decimal.Inexact`) or parses to a `Money` whose `format` body (currency prefix stripped) re-parses to an exactly equal value. Inputs mix hard-coded edge strings, random ASCII/UTF-8, and generated signed/decimal/exponent-like text. |
| `money add sub round trip` | `Money.add`, `Money.sub` | For random minor amounts in ±5,000,000,000: `(a + b) - b` and `(a - b) + b` both equal `a` exactly. |
| `allocate shares sum to total for arbitrary weights` | `Money.allocate`, `Money.sum` | For random 1–8 weights (first positive, zeros allowed) and totals 0–10,000,000 cents: `Money.sum(shares)` equals the original total and no share is negative. |
| `tax_on net plus tax equals gross` | `tax.breakdown`, `tax.tax_on`, `Money.add` | For random amounts ±10,000,000 cents, VAT rates 0–4000 bps, all seven `decimal.Rounding` modes: `gross == net + tax`, `breakdown.tax == tax_on(net)`, and the net is preserved. |
| `invoice total equals sum of line gross` | `Invoice.totals`, `LineItem.net/tax/gross` | For random 0–6 lines (quantity at 3-decimal scale, price ±100,000,000 cents, VAT 0–4000 bps): the recomputed `totals.total` equals the sum of per-line gross, `subtotal` equals the sum of nets, and `tax` equals the sum of taxes. |
| `proration monotonic bounds` | `proration.prorate` | For 0 ≤ kept_days ≤ total_days ≤ 400, amounts 0–10,000,000 cents, and every rounding mode: `0 <= prorate <= amount` and `prorate(kept) <= prorate(kept + 1)` (clamped at `total_days`). |
| `usage ingest idempotence` | `UsageLedger.ingest`, `UsageLedger.total` | Ingesting the same event twice yields `Accepted` then `Duplicate` and leaves the exact total unchanged. |
| `audit chain verifies after arbitrary payload sequences` | `AuditLog.append`, `AuditLog.verify`, `verify_chain`, `AuditLog.head/root` | After each append of arbitrary empty/ASCII/UTF-8 payloads the chain still verifies, sequence numbers and previous-hash links hold, entries/payloads pass `verify_chain`, and the head/root match the entries. |

## Commands

From the repository root:

```sh
export PATH="$HOME/.blood/bin:$PATH"

# default seeds 0..7 for the property suite
blood --db /tmp/wg-H6-db test weregild/fuzz_tests.blood

# coverage-guided campaign, N candidates or Ns seconds per target
blood --db /tmp/wg-H6-db test weregild/fuzz_tests.blood --fuzz 60
blood --db /tmp/wg-H6-db test weregild/fuzz_tests.blood --fuzz 30s

# pin a seed, or replay/shrink a failing token
blood --db /tmp/wg-H6-db test weregild/fuzz_tests.blood --seed 7
blood --db /tmp/wg-H6-db test weregild/fuzz_tests.blood --replay <bt1_token>

# whole-package finish checks
blood --db /tmp/wg-H6-db check weregild
blood --db /tmp/wg-H6-db lint weregild
blood --db /tmp/wg-H6-db test weregild
blood --db /tmp/wg-H6-db run weregild.gates.main -- weregild
```

## Latest result (2026-12-28)

- Default run: 8/8 tape tests pass, 8 cases each.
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
- Whole package: `blood test weregild` -> 227 passed, 0 failed; `blood check weregild` -> ok;
  `blood lint weregild` -> 0 findings; `weregild.gates.main` -> `G0 no-float: OK (29 files scanned)`.
- Lint of the property file: `blood --db /tmp/wg-H6-db lint weregild/fuzz_tests.blood` -> 0 findings.
- No counterexamples were found; no source bugs were fixed in this lane.

## Coag campaign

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
`bt1_12_coag-example_7204577530465901098_365985663_1439981972` (446,673 exec/s).

## Coag targets in `weregild.fuzz` (L2)

`weregild.fuzz` is the workspace member that implements `coag.campaign.Target` over the
weregild invariants (the package is already locked in `workspace.blood` / `package.lock`):
`MoneyParseTarget` (WER-08/WER-06 parse round-trip), `MoneyAddTarget` (WER-09/WER-06
add/sub round-trip), `AllocateTarget` (WER-07 allocation conservation) and `TaxTarget`
(WER-11 `gross = net + tax`, tax agrees with `tax_on`). Each target draws its input from
`std.Tape`, reports edge buckets from the input shape, and calls
`coag.campaign.Coverage.fail` with a `verify.FailureId` in suite `weregild.fuzz` when an
invariant is violated; otherwise it returns `Coverage.hit(edges)`.

`main` runs all four targets with one campaign per target and prints the summary JSON.
Arguments are `seed execs_per_target workers work_dir out_json`; defaults are
`20261228 512 2 /tmp/wg-fuzz-work /tmp/wg-fuzz-evidence.json`. Use a fresh work directory
for a clean corpus store (the ledger is appended under `work_dir/ledger.jsonl`).

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood --db /tmp/wg-L2-db check weregild.fuzz
blood --db /tmp/wg-L2-db lint weregild.fuzz
blood --db /tmp/wg-L2-db test weregild.fuzz
blood --db /tmp/wg-L2-db build weregild.fuzz.main -o /tmp/wg-fuzz

rm -rf /tmp/wg-fuzz-work
/tmp/wg-fuzz 20261228 512 2 /tmp/wg-fuzz-work /tmp/wg-fuzz-evidence.json
cp /tmp/wg-fuzz-evidence.json proof/coag_campaign.json
```

Measured result (2026-12-28, seed 20261228, 512 execs per target, 2 workers, 2048 execs
total; corpus + ledger in `/tmp/wg-fuzz-work`):

| Target | INV | execs | failures | edges | corpus | exec/s | verdict |
|---|---|---:|---:|---:|---:|---:|---|
| `wer-08-parse` | WER-08/WER-06 | 512 | 0 | 750 | 141 | 84,424 | Sampled |
| `wer-06-add-sub` | WER-09/WER-06 | 512 | 0 | 503 | 256 | 47,631 | Sampled |
| `wer-07-allocate` | WER-07 | 512 | 0 | 169 | 93 | 12,192 | Sampled |
| `wer-11-tax` | WER-11 | 512 | 0 | 380 | 215 | 49,996 | Sampled |

Totals: 2048 cases, 0 failures, 0 replayed witnesses, 0 drifts. Evidence is saved at
`proof/coag_campaign.json`. `blood test weregild.fuzz` runs four deterministic target
regression tests (16 fresh tape seeds each, citing WER-06/07/08/09/11) -> 4 passed.
`weregild.fuzz` check -> ok; lint -> 0 findings. The earlier H6 smoke run above is separate
and remains reproducible from `~/Documents/repos/coag`.

The property suite itself is driven by Blood's built-in `--fuzz` campaign, which needs no
extra package or manifest change.
