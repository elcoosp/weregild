#!/usr/bin/env bash
# tools/tla_refund.sh — TLC gate for specs/weregild_refund.tla.
#
# Runs five configs with the pinned sTLA+ TLC (no JVM):
#   main              refund ledger conservation, bound, monotonicity, record
#                     consistency, append-only and failure no-mutation: no error;
#   mutant-nopaid     a refund records without lowering paid: must fail;
#   mutant-negative   a refund larger than paid is accepted: must fail;
#   mutant-record-on-fail a failed refund still appends a record: must fail;
#   mutant-nooutstanding a refund lowers paid without raising outstanding: must fail.
#
# TLC binary: $TLC_SH, or tlc.sh on PATH, or the vendored tools/tla/tlc.sh, or
#   ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+ v1.14.0).
# The gate fails on zero work and requires INVARIANT Inv in every config, the
# docs/TLA_REFUND.md description, proof/tla_refund.json, and the inv.toml
# WER-36 mechanism note citing the model and this gate.
#
# Usage: tools/tla_refund.sh    # exit 0 when expected verdicts all match
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="$ROOT/specs/weregild_refund.tla"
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/weregild-refund-tla.XXXXXX")"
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

require_invariant() { # <cfg>
  local cfg="$1"
  grep -qE '^INVARIANT[[:space:]]+Inv[[:space:]]*$' "$CFG_DIR/$cfg" \
    || fail "$cfg does not enable INVARIANT Inv (zero work is a failure)"
}

wer36_note() {
  awk '/^id = "WER-36"/{f=1} f && /^\[\[inv\]\]/{f=0} f' "$ROOT/inv.toml"
}

require_artifacts() {
  [[ -s "$ROOT/docs/TLA_REFUND.md" ]] \
    || fail "docs/TLA_REFUND.md is missing or empty"
  grep -q "specs/weregild_refund.tla" "$ROOT/docs/TLA_REFUND.md" \
    || fail "docs/TLA_REFUND.md does not describe specs/weregild_refund.tla"
  [[ -s "$ROOT/proof/tla_refund.json" ]] \
    || fail "proof/tla_refund.json is missing or empty"
  grep -q '"gate": "TLA-REFUND"' "$ROOT/proof/tla_refund.json" \
    || fail "proof/tla_refund.json does not name the TLA-REFUND gate"
  wer36_note | grep -q "specs/weregild_refund.tla" \
    || fail "inv.toml WER-36 mechanism note does not cite specs/weregild_refund.tla"
  wer36_note | grep -q "tools/tla_refund.sh" \
    || fail "inv.toml WER-36 mechanism note does not cite tools/tla_refund.sh"
}

require_artifacts

require_invariant "weregild_refund.cfg"
run_tlc "weregild_refund.cfg" main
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

check_mutant "weregild_refund-mutant-nopaid.cfg" mutant_nopaid "mutant-nopaid"
check_mutant "weregild_refund-mutant-negative.cfg" mutant_negative "mutant-negative"
check_mutant "weregild_refund-mutant-record-on-fail.cfg" mutant_record_on_fail "mutant-record-on-fail"
check_mutant "weregild_refund-mutant-nooutstanding.cfg" mutant_nooutstanding "mutant-nooutstanding"

echo "tla gate: OK (5 configs, model $MODEL)"
