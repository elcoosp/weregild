#!/usr/bin/env bash
# tools/tla_idempotency.sh — TLC gate for specs/weregild_invoice_idempotency.tla.
#
# Runs four configs with the pinned sTLA+ TLC (no JVM):
#   main           fixed InvoiceBook idempotency (ReplayLookup, RebindKeepsJournal): no error;
#   mutant-replay  replay lookup disabled: must fail (double-apply/duplicate journal entry);
#   mutant-failed  failed command records a journal entry: must fail;
#   mutant-rebind  rebind drops the journal: must fail (cross-period replay lost).
#
# TLC binary: $TLC_SH, or tlc.sh on PATH, or
#   ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+ v1.14.0).
# The gate fails on zero work: a config that generates no states is a failure.
#
# Usage: tools/tla_idempotency.sh    # exit 0 when the expected verdicts all match
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="$ROOT/specs/weregild_invoice_idempotency.tla"
CFG_DIR="$ROOT/specs"

TLC_SH="${TLC_SH:-}"
if [[ -z "$TLC_SH" ]]; then
  if [[ -x "$ROOT/tools/tla/tlc.sh" ]]; then
    TLC_SH="$ROOT/tools/tla/tlc.sh"
  elif command -v tlc.sh >/dev/null 2>&1; then
    TLC_SH="$(command -v tlc.sh)"
  elif [[ -x "$HOME/.capy/artifacts/captain-bloody/scripts/tlc.sh" ]]; then
    TLC_SH="$HOME/.capy/artifacts/captain-bloody/scripts/tlc.sh"
  elif [[ -n "${STLA_BIN:-}" && -x "$STLA_BIN" ]]; then
    TLC_SH=""
  else
    echo "tla gate: no tlc.sh found (set TLC_SH, or install ~/.capy/artifacts/captain-bloody/scripts/tlc.sh)" >&2
    exit 2
  fi
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/weregild-tla.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

run_tlc() { # <cfg> <name> -> writes $WORK/<name>.log
  local cfg="$1" name="$2"
  local metadir="$WORK/meta-$name" specname
  specname="$(basename "$MODEL")"
  cp "$MODEL" "$WORK/$specname"
  cp "$CFG_DIR/$cfg" "$WORK/$cfg"
  if [[ -n "$TLC_SH" ]]; then
    (cd "$WORK" && "$TLC_SH" "$specname" "$cfg" -- -metadir "$metadir" -workers 4 > "$WORK/$name.log" 2>&1) || true
  else
    (cd "$WORK" && "$STLA_BIN" tlc -config "$cfg" -metadir "$metadir" -workers 4 "$specname" > "$WORK/$name.log" 2>&1) || true
  fi
}

states_of() { # <log> -> "generated distinct"
  local out n
  out="$(grep -E 'states generated, [0-9]+ distinct states found' "$1" | tail -1 \
    | sed -E 's/^([0-9,]+) states generated, ([0-9,]+) distinct states found.*/\1 \2/' \
    | tr -d ',' || true)"
  if [[ -n "$out" ]]; then
    echo "$out"
    return
  fi
  n="$(grep -E 'Computed [0-9]+ initial states' "$1" | tail -1 \
    | sed -E 's/^Computed ([0-9]+) initial states.*/\1/' || true)"
  if [[ -n "$n" ]]; then
    echo "$n $n"
  fi
}

fail() {
  echo "tla gate: FAIL — $1" >&2
  shift || true
  for f in "$@"; do
    echo "--- $f" >&2
    tail -25 "$f" >&2 || true
  done
  exit 1
}

nonzero_work() { # <log> <name>
  local counts gen
  counts="$(states_of "$1")"
  gen="$(echo "$counts" | awk '{print $1}')"
  if [[ -z "$gen" || "$gen" -eq 0 ]]; then
    fail "$2 generated zero states (zero work is a failure)" "$1"
  fi
  echo "$counts"
}

run_tlc "weregild_invoice_idempotency.cfg" main
main_counts="$(nonzero_work "$WORK/main.log" main)"
grep -q "No error has been found" "$WORK/main.log" \
  || fail "main config found an error (expected no error)" "$WORK/main.log"
echo "tla gate: main          PASS (states generated/distinct: $main_counts)"

run_tlc "weregild_invoice_idempotency-mutant-replay.cfg" mutant_replay
replay_counts="$(nonzero_work "$WORK/mutant_replay.log" mutant_replay)"
grep -q "Error: Invariant Inv is violated" "$WORK/mutant_replay.log" \
  || fail "mutant-replay did not fail (model lost sensitivity to replay lookup)" "$WORK/mutant_replay.log"
echo "tla gate: mutant-replay PASS (expected counterexample; states generated/distinct: $replay_counts)"

run_tlc "weregild_invoice_idempotency-mutant-failed.cfg" mutant_failed
failed_counts="$(nonzero_work "$WORK/mutant_failed.log" mutant_failed)"
grep -q "Error: Invariant Inv is violated" "$WORK/mutant_failed.log" \
  || fail "mutant-failed did not fail (model lost sensitivity to failed-command no-record)" "$WORK/mutant_failed.log"
echo "tla gate: mutant-failed PASS (expected counterexample; states generated/distinct: $failed_counts)"

run_tlc "weregild_invoice_idempotency-mutant-rebind.cfg" mutant_rebind
rebind_counts="$(nonzero_work "$WORK/mutant_rebind.log" mutant_rebind)"
grep -q "Error: Invariant Inv is violated" "$WORK/mutant_rebind.log" \
  || fail "mutant-rebind did not fail (model lost sensitivity to cross-period journal preservation)" "$WORK/mutant_rebind.log"
echo "tla gate: mutant-rebind PASS (expected counterexample; states generated/distinct: $rebind_counts)"

echo "tla gate: OK (4 configs, model $MODEL)"
