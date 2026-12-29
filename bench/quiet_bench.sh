#!/usr/bin/env bash
# Quiet-host measurement (crew rule: publish a wall-clock claim only when the 1-minute load
# average is under 8). Refuses to run when loaded unless --force is given.
#
# Usage: bash bench/quiet_bench.sh [--force]
# Output: bench/quiet/quiet-<UTC timestamp>.txt (load before/after, both harnesses, samples=5)
set -euo pipefail
export PATH="$HOME/.blood/bin:$PATH" BLOOD_TOOLCHAIN=local
repo="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo"
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
outdir="$repo/bench/quiet"
mkdir -p "$outdir"
out="$outdir/quiet-$stamp.txt"

load1() { uptime | sed -E 's/.*load averages?: *([0-9.]+).*/\1/'; }
load="$(load1)"
if [ "${1:-}" != "--force" ] && awk -v l="$load" 'BEGIN { exit !(l >= 8) }'; then
  echo "refused: 1-minute load average is $load (need < 8). Re-run when quiet." >&2
  exit 2
fi

{
  echo "started: $(date -u +%Y-%m-%dT%H:%M:%SZ)  load1=$load"
  echo "## weregild bench compare (samples=5)"
  blood bench weregild.bench --samples 5 --warmup-ms 50 --min-ms 50 --compare bench/baseline.json
  echo "## competitor money-layer compare (weregild vs blood-money, 1 interleaved round, samples=5)"
  SAMPLES=5 bash bench/competitor/compare.sh 1
  echo "finished: $(date -u +%Y-%m-%dT%H:%M:%SZ)  load1=$(load1)"
} 2>&1 | tee "$out"
echo "wrote $out"
