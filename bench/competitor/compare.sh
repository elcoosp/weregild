#!/usr/bin/env bash
# Side-by-side money-layer benchmark: weregild vs kamn/blood-money (scratch copy of the clone).
#
# Usage: bash bench/competitor/compare.sh [ROUNDS] [SCRATCH_DIR]
#   ROUNDS       interleaved rounds, default 3
#   SCRATCH_DIR  where the competitor clone and its bench copy live,
#                default ~/.capy/work/wg-competitors/bm-bench
#
# The competitor's num.blood is package-private, so its benches are added to a scratch copy
# of the clone (never this repository): src/bench_marks.blood from
# bench/competitor/blood-money_bench_marks.blood. Both sides run with the same
# `blood bench --samples "$samples" --warmup-ms 50 --min-ms 50` settings. The shared Mac mini is
# often loaded (load average 70-90): report the median AND the minimum of the rounds, and
# treat differences under ~2x as a tie. Instruction counts (`insts`) are load-independent.
set -euo pipefail
export PATH="$HOME/.blood/bin:$PATH"
repo="$(cd "$(dirname "$0")/../.." && pwd)"
rounds="${1:-3}"
samples="${SAMPLES:-8}"
scratch="${2:-$HOME/.capy/work/wg-competitors/bm-bench}"
out="$repo/bench/competitor/rounds.txt"

if [ ! -d "$scratch" ]; then
  git clone --depth 1 https://github.com/kamn/blood-money.git "$scratch"
fi
if [ ! -f "$scratch/src/bench_marks.blood" ]; then
  cp "$repo/bench/competitor/blood-money_bench_marks.blood" "$scratch/src/bench_marks.blood"
fi
# The competitor clone may carry a lockfile from an older Blood toolchain: bring its std
# dependency pins up to the installed one (idempotent, quiet).
(cd "$scratch" && blood pkg update >/dev/null 2>&1 || true)

: > "$out"
for r in $(seq 1 "$rounds"); do
  echo "== round $r weregild" >> "$out"
  (cd "$repo" && blood bench weregild.bench -k money_ --samples "$samples" --warmup-ms 50 --min-ms 50 2>&1 \
    | grep '^weregild\.bench\.' >> "$out" || true)
  echo "== round $r blood-money" >> "$out"
  (cd "$scratch" && blood bench -k bench_bm_ --samples "$samples" --warmup-ms 50 --min-ms 50 2>&1 \
    | grep '^money\.bench_bm_' >> "$out" || true)
done
echo "wrote $out"
