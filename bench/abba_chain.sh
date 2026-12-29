#!/usr/bin/env bash
# ABBA comparison of the dependent 1,000-amount chain sum: weregild Money.add vs
# kamn/blood-money Num.add (bench/competitor scratch clone). Records load1 before/after.
# Usage: bash bench/abba_chain.sh [PAIRS] [SCRATCH]
set -euo pipefail
export PATH="$HOME/.blood/bin:$PATH" BLOOD_TOOLCHAIN=local
repo="$(cd "$(dirname "$0")/.." && pwd)"
pairs="${1:-3}"
scratch="${2:-$HOME/.capy/work/wg-competitors/bm-bench}"
load1() { uptime | sed -E 's/.*load averages?: *([0-9.]+).*/\1/'; }
a() { (cd "$repo" && blood bench weregild.bench -k money_chain_sum_1000 --samples 5 --warmup-ms 30 --min-ms 30 2>&1 | awk '/bench_money_chain_sum_1000/ {print $2}'); }
b() { (cd "$scratch" && blood bench -k bench_bm_num_chain_sum_1000 --samples 5 --warmup-ms 30 --min-ms 30 2>&1 | awk '/bench_bm_num_chain_sum_1000/ {print $2}'); }
echo "load1_before=$(load1)"
for i in $(seq 1 "$pairs"); do
  echo "A $(a)"
  echo "B $(b)"
  echo "B $(b)"
  echo "A $(a)"
done
echo "load1_after=$(load1)"
