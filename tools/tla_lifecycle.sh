#!/usr/bin/env bash
# tools/tla_lifecycle.sh — TLC gate for specs/weregild_lifecycle.tla.
#
# Runs six configs with the pinned sTLA+ TLC (no JVM):
#   main                     legal transitions, Paid/Void terminal, numbering: no error;
#   mutant-reopen            Paid reopens to Draft: must fail;
#   mutant-void-exit         Void leaves to Issued: must fail;
#   mutant-duplicate         a book reuses its previous number: must fail;
#   mutant-gap               the counter skips a number: must fail;
#   mutant-format            numbers use the wrong prefix/padding: must fail.
#
# TLC binary: $TLC_SH, or tlc.sh on PATH, or the vendored tools/tla/tlc.sh, or
#   ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+ v1.14.0).
# The gate fails on zero work and requires INVARIANT Inv in every config, the
# docs/TLA_LIFECYCLE.md description, proof/tla_lifecycle.json, and the
# inv.toml WER-04 and WER-22 mechanism notes citing the model and this gate.
#
# Usage: tools/tla_lifecycle.sh    # exit 0 when expected verdicts all match
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="$ROOT/specs/weregild_lifecycle.tla"
CFG_DIR="$ROOT/specs"

TLC_SH="${TLC_SH:-}"
if [[ -z "$TLC_SH" ]]; then
  if command -v tlc.sh >/dev/null 2>&1; then
    TLC_SH="$(command -v tlc.sh)"
  elif [[ -x "$ROOT/tools/tla/tlc.sh" ]]; then
    TLC_SH="$ROOT/tools/tla/tlc.sh"
  elif [[ -x "$HOME/.capy/artifacts/captain-bloody/scripts/tlc.sh" ]]; then
    TLC_SH="$HOME/.capy/artifacts/captain-bloody/scripts/tlc.sh"
  elif [[ -n "${STLA_BIN:-}" && -x "$STLA_BIN" ]]; then
    TLC_SH=""
  else
    echo "tla gate: no tlc.sh found (set TLC_SH, or use vendored tools/tla/tlc.sh)" >&2
    exit 2
  fi
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/weregild-lifecycle-tla.XXXXXX")"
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

inv_note() { # <id>
  awk -v id="id = \"$1\"" '$0 == id {f=1} f && /^\[\[inv\]\]/ && $0 != id {f=0} f' "$ROOT/inv.toml"
}

require_artifacts() {
  [[ -s "$ROOT/docs/TLA_LIFECYCLE.md" ]] \
    || fail "docs/TLA_LIFECYCLE.md is missing or empty"
  grep -q "specs/weregild_lifecycle.tla" "$ROOT/docs/TLA_LIFECYCLE.md" \
    || fail "docs/TLA_LIFECYCLE.md does not describe specs/weregild_lifecycle.tla"
  [[ -s "$ROOT/proof/tla_lifecycle.json" ]] \
    || fail "proof/tla_lifecycle.json is missing or empty"
  grep -q '"gate": "TLA-LIFECYCLE"' "$ROOT/proof/tla_lifecycle.json" \
    || fail "proof/tla_lifecycle.json does not name the TLA-LIFECYCLE gate"
  for id in WER-04 WER-22; do
    inv_note "$id" | grep -q "specs/weregild_lifecycle.tla" \
      || fail "inv.toml $id mechanism note does not cite specs/weregild_lifecycle.tla"
    inv_note "$id" | grep -q "tools/tla_lifecycle.sh" \
      || fail "inv.toml $id mechanism note does not cite tools/tla_lifecycle.sh"
  done
}

require_artifacts

require_invariant "weregild_lifecycle.cfg"
run_tlc "weregild_lifecycle.cfg" main
main_counts="$(nonzero_work "$WORK/main.log" main)"
grep -q "No error has been found" "$WORK/main.log" \
  || fail "main config found an error (expected no error)" "$WORK/main.log"
echo "tla gate: main               PASS (states generated/distinct: $main_counts)"

check_mutant() { # <cfg> <name> <label>
  local cfg="$1" name="$2" label="$3" counts
  require_invariant "$cfg"
  run_tlc "$cfg" "$name"
  counts="$(nonzero_work "$WORK/$name.log" "$name")"
  grep -q "Error: Invariant Inv is violated" "$WORK/$name.log" \
    || fail "$label did not fail (model lost sensitivity)" "$WORK/$name.log"
  echo "tla gate: $label PASS (expected counterexample; states generated/distinct: $counts)"
}

check_mutant "weregild_lifecycle-mutant-reopen.cfg" mutant_reopen "mutant-reopen"
check_mutant "weregild_lifecycle-mutant-void-exit.cfg" mutant_void_exit "mutant-void-exit"
check_mutant "weregild_lifecycle-mutant-duplicate.cfg" mutant_duplicate "mutant-duplicate"
check_mutant "weregild_lifecycle-mutant-gap.cfg" mutant_gap "mutant-gap"
check_mutant "weregild_lifecycle-mutant-format.cfg" mutant_format "mutant-format"

echo "tla gate: OK (6 configs, model $MODEL)"
