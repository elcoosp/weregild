#!/usr/bin/env bash
# tools/tla_allocation.sh — TLC gate for specs/weregild_allocation.tla.
#
# Runs eight configs with the pinned sTLA+ TLC (no JVM):
#   main                  largest-remainder conservation, floor/ceil bounds,
#                         non-negativity and tie-breaking determinism: no error;
#   mutant-round-down     allocate every floor and drop the leftover: must fail;
#   mutant-ceil           allocate ceil instead of floor: must fail;
#   mutant-lost-remainder distribute leftover-1 units: must fail;
#   mutant-tiebreak-reverse break remainder ties toward the later index: must fail;
#   mutant-extra-first    give the whole leftover to index 1: must fail;
#   mutant-negative       subtract one unit from index 1: must fail;
#   mutant-complement-remainder rank shares by the complement remainder: must fail.
#
# TLC binary: $TLC_SH, or tlc.sh on PATH, or the vendored tools/tla/tlc.sh, or
#   ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+ v1.14.0).
# The gate fails on zero work and requires INVARIANT Inv in every config, the
# docs/TLA_ALLOCATION.md description, proof/tla_allocation.json, and the
# inv.toml WER-07 mechanism note citing the model and this gate.
#
# Usage: tools/tla_allocation.sh    # exit 0 when expected verdicts all match
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="$ROOT/specs/weregild_allocation.tla"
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
    echo "tla gate: no tlc.sh found (set TLC_SH, or use vendored tools/tla/tlc.sh)" >&2
    exit 2
  fi
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/weregild-allocation-tla.XXXXXX")"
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
  n="$(grep -oE 'Computed [0-9]+ initial states' "$1" | tail -1 \
    | grep -oE '[0-9]+' || true)"
  if [[ -z "$n" ]]; then
    n="$(grep -oE 'Finished computing initial states: [0-9]+' "$1" | tail -1 \
      | grep -oE '[0-9]+' || true)"
  fi
  if [[ -z "$n" ]] && grep -q 'Invariant Inv is violated by the initial state' "$1"; then
    n="1"
  fi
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

require_invariant_file() { # <cfg file>
  local cfg_file="$1"
  grep -qE '^INVARIANT[[:space:]]+Inv[[:space:]]*$' "$cfg_file" \
    || fail "$(basename "$cfg_file") does not enable INVARIANT Inv (zero work is a failure)"
}

require_invariant() { # <cfg>
  require_invariant_file "$CFG_DIR/$1"
}

wer07_note() {
  awk '/^id = "WER-07"/{f=1} f && /^\[\[inv\]\]/{f=0} f' "$ROOT/inv.toml"
}

require_artifacts() {
  [[ -s "$ROOT/docs/TLA_ALLOCATION.md" ]] \
    || fail "docs/TLA_ALLOCATION.md is missing or empty"
  grep -q "specs/weregild_allocation.tla" "$ROOT/docs/TLA_ALLOCATION.md" \
    || fail "docs/TLA_ALLOCATION.md does not describe specs/weregild_allocation.tla"
  [[ -s "$ROOT/proof/tla_allocation.json" ]] \
    || fail "proof/tla_allocation.json is missing or empty"
  grep -q '"gate": "TLA-ALLOCATION"' "$ROOT/proof/tla_allocation.json" \
    || fail "proof/tla_allocation.json does not name the TLA-ALLOCATION gate"
  wer07_note | grep -q "specs/weregild_allocation.tla" \
    || fail "inv.toml WER-07 mechanism note does not cite specs/weregild_allocation.tla"
  wer07_note | grep -q "tools/tla_allocation.sh" \
    || fail "inv.toml WER-07 mechanism note does not cite tools/tla_allocation.sh"
}

selftest_guards() {
  : > "$WORK/zero.log"
  if ( nonzero_work "$WORK/zero.log" selftest ) >/dev/null 2>&1; then
    fail "zero-work guard did not fail on an empty run"
  fi
  printf 'SPECIFICATION Spec\nINVARIANT InvX\n' > "$WORK/noinv.cfg"
  if ( require_invariant_file "$WORK/noinv.cfg" ) >/dev/null 2>&1; then
    fail "missing-INVARIANT guard did not fail on a config without INVARIANT Inv"
  fi
}

require_artifacts
selftest_guards

require_invariant "weregild_allocation.cfg"
run_tlc "weregild_allocation.cfg" main
main_counts="$(nonzero_work "$WORK/main.log" main)"
grep -q "No error has been found" "$WORK/main.log" \
  || fail "main config found an error (expected no error)" "$WORK/main.log"
echo "tla gate: main                       PASS (states generated/distinct: $main_counts)"

check_mutant() { # <cfg> <name> <label>
  local cfg="$1" name="$2" label="$3" counts
  require_invariant "$cfg"
  run_tlc "$cfg" "$name"
  counts="$(nonzero_work "$WORK/$name.log" "$name")"
  grep -q "Error: Invariant Inv is violated" "$WORK/$name.log" \
    || fail "$label did not fail (model lost sensitivity)" "$WORK/$name.log"
  echo "tla gate: $label PASS (expected counterexample; states generated/distinct: $counts)"
}

check_mutant "weregild_allocation-mutant-round-down.cfg" mutant_round_down "mutant-round-down"
check_mutant "weregild_allocation-mutant-ceil.cfg" mutant_ceil "mutant-ceil"
check_mutant "weregild_allocation-mutant-lost-remainder.cfg" mutant_lost_remainder "mutant-lost-remainder"
check_mutant "weregild_allocation-mutant-tiebreak-reverse.cfg" mutant_tiebreak_reverse "mutant-tiebreak-reverse"
check_mutant "weregild_allocation-mutant-extra-first.cfg" mutant_extra_first "mutant-extra-first"
check_mutant "weregild_allocation-mutant-negative.cfg" mutant_negative "mutant-negative"
check_mutant "weregild_allocation-mutant-complement-remainder.cfg" mutant_complement_remainder "mutant-complement-remainder"

echo "tla gate: OK (8 configs, model $MODEL)"
