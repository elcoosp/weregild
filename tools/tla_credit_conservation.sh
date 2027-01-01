#!/usr/bin/env bash
# tools/tla_credit_conservation.sh — TLC gate for specs/weregild_credit_conservation.tla.
#
# Runs seven configs with the pinned sTLA+ TLC (no JVM):
#   main                        credit-note arithmetic, cumulative gross bound,
#                               journal consistency and refusal no-change,
#                               checked against an independent oracle: no error;
#   mutant-allow-over-credit    accept a credit past the gross bound: must fail;
#   mutant-bound-off-by-one     the cumulative bound is off by one: must fail;
#   mutant-record-on-failure    a refused credit appends a journal entry: must fail;
#   mutant-duplicate-credit     a repeated key credits again instead of replaying: must fail;
#   mutant-tax-not-summed       tax is 0 instead of the sum of line taxes: must fail;
#   mutant-wrong-oracle         the independent oracle is off by one: must fail.
#
# TLC binary: $TLC_SH, the vendored tools/tla/tlc.sh first, then tlc.sh on PATH,
#   or ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+ v1.14.0).
# TLC exits 12 on an invariant violation. The gate fails on zero work, requires
# INVARIANT Inv in every config, docs/TLA_CREDIT_CONSERVATION.md,
# proof/tla_credit_conservation.json, and the inv.toml WER-29 mechanism note
# citing the model and this gate.
#
# Usage: tools/tla_credit_conservation.sh    # exit 0 when expected verdicts all match
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="$ROOT/specs/weregild_credit_conservation.tla"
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/weregild-credit-conservation-tla.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

TLC_RC=0
run_tlc() { # <cfg> <name> -> writes $WORK/<name>.log, sets TLC_RC
  local cfg="$1" name="$2"
  local metadir="$WORK/meta-$name" specname
  specname="$(basename "$MODEL")"
  cp "$MODEL" "$WORK/$specname"
  cp "$CFG_DIR/$cfg" "$WORK/$cfg"
  TLC_RC=0
  if [[ -n "$TLC_SH" ]]; then
    (cd "$WORK" && "$TLC_SH" "$specname" "$cfg" -- -metadir "$metadir" -workers 4 > "$WORK/$name.log" 2>&1) || TLC_RC=$?
  else
    (cd "$WORK" && "$STLA_BIN" tlc -config "$cfg" -metadir "$metadir" -workers 4 "$specname" > "$WORK/$name.log" 2>&1) || TLC_RC=$?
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

wer29_note() {
  awk '/^id = "WER-29"/{f=1} f && /^\[\[inv\]\]/{f=0} f' "$ROOT/inv.toml"
}

require_artifacts() {
  [[ -s "$ROOT/docs/TLA_CREDIT_CONSERVATION.md" ]] \
    || fail "docs/TLA_CREDIT_CONSERVATION.md is missing or empty"
  grep -q "specs/weregild_credit_conservation.tla" "$ROOT/docs/TLA_CREDIT_CONSERVATION.md" \
    || fail "docs/TLA_CREDIT_CONSERVATION.md does not describe specs/weregild_credit_conservation.tla"
  [[ -s "$ROOT/proof/tla_credit_conservation.json" ]] \
    || fail "proof/tla_credit_conservation.json is missing or empty"
  grep -q '"gate": "TLA-CREDIT-CONSERVATION"' "$ROOT/proof/tla_credit_conservation.json" \
    || fail "proof/tla_credit_conservation.json does not name the TLA-CREDIT-CONSERVATION gate"
  wer29_note | grep -q "specs/weregild_credit_conservation.tla" \
    || fail "inv.toml WER-29 mechanism note does not cite specs/weregild_credit_conservation.tla"
  wer29_note | grep -q "tools/tla_credit_conservation.sh" \
    || fail "inv.toml WER-29 mechanism note does not cite tools/tla_credit_conservation.sh"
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

shopt -s nullglob
CONFIGS=("$CFG_DIR"/weregild_credit_conservation*.cfg)
if [[ "${#CONFIGS[@]}" -lt 7 ]]; then
  fail "expected at least 7 credit conservation configs, found ${#CONFIGS[@]} (zero work is a failure)"
fi

require_invariant "weregild_credit_conservation.cfg"
run_tlc "weregild_credit_conservation.cfg" main
main_counts="$(nonzero_work "$WORK/main.log" main)"
[[ "$TLC_RC" -eq 0 ]] \
  || fail "main config exited $TLC_RC (expected 0)" "$WORK/main.log"
grep -q "No error has been found" "$WORK/main.log" \
  || fail "main config found an error (expected no error)" "$WORK/main.log"
echo "tla gate: main                                PASS (states generated/distinct: $main_counts)"

check_mutant() { # <cfg> <name> <label>
  local cfg="$1" name="$2" label="$3" counts
  require_invariant "$cfg"
  run_tlc "$cfg" "$name"
  counts="$(nonzero_work "$WORK/$name.log" "$name")"
  [[ "$TLC_RC" -eq 12 ]] \
    || fail "$label exited $TLC_RC (expected 12, invariant violation)" "$WORK/$name.log"
  grep -q "Error: Invariant Inv is violated" "$WORK/$name.log" \
    || fail "$label did not fail (model lost sensitivity)" "$WORK/$name.log"
  echo "tla gate: $label PASS (expected counterexample; states generated/distinct: $counts)"
}

check_mutant "weregild_credit_conservation-mutant-allow-over-credit.cfg" mutant_allow_over_credit "mutant-allow-over-credit"
check_mutant "weregild_credit_conservation-mutant-bound-off-by-one.cfg" mutant_bound_off_by_one "mutant-bound-off-by-one"
check_mutant "weregild_credit_conservation-mutant-record-on-failure.cfg" mutant_record_on_failure "mutant-record-on-failure"
check_mutant "weregild_credit_conservation-mutant-duplicate-credit.cfg" mutant_duplicate_credit "mutant-duplicate-credit"
check_mutant "weregild_credit_conservation-mutant-tax-not-summed.cfg" mutant_tax_not_summed "mutant-tax-not-summed"
check_mutant "weregild_credit_conservation-mutant-wrong-oracle.cfg" mutant_wrong_oracle "mutant-wrong-oracle"

echo "tla gate: OK (7 configs, model $MODEL)"
