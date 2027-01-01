#!/usr/bin/env bash
# tools/tla_totality.sh — TLC gate for specs/weregild_totality.tla.
#
# Runs twelve configs with the pinned sTLA+ TLC (no JVM):
#   main                              WER-17 totality: no public API traps
#                                     on bad input, every failure is a declared
#                                     error, no unchecked indexing or division
#                                     by zero on a reachable path, against an
#                                     independent oracle: no error;
#   mutant-divzero-guard              remove the zero-divisor guard (trap): must fail;
#   mutant-cast-unchecked             remove Money.minor range guards (trap): must fail;
#   mutant-cycle-inverted-accepted    accept an inverted cycle (oracle): must fail;
#   mutant-cycle-overflow-accepted    accept an overflowing cycle length: must fail;
#   mutant-saturate-wrap              non-saturating subtraction (trap): must fail;
#   mutant-tiers-unchecked-index      index tiers[0] on an empty tier table (trap): must fail;
#   mutant-usage-validate-weak        accept an empty usage event id (oracle): must fail;
#   mutant-fx-custom-duplicate        accept duplicate custom rate codes (oracle): must fail;
#   mutant-fx-unwrap-none             unwrap a missing currency lookup (trap): must fail;
#   mutant-einvoice-wrong-leap        wrong century leap rule (oracle): must fail;
#   mutant-oracle-non-identity        the independent oracle is perturbed: must fail.
#
# TLC binary: $TLC_SH, the vendored tools/tla/tlc.sh first, then tlc.sh on PATH,
#   or ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+ v1.14.0).
# TLC exits 12 on an invariant violation. The gate fails on zero work (no configs
# or no generated states), requires INVARIANT Inv in every config, self-tests the
# zero-work and missing-INVARIANT guards, and requires docs/TLA_TOTALITY.md,
# proof/tla_totality.json and the inv.toml WER-17 mechanism note citing the model
# and this gate.
#
# Usage: tools/tla_totality.sh    # exit 0 when expected verdicts all match
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="$ROOT/specs/weregild_totality.tla"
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/weregild-totality-tla.XXXXXX")"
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

wer17_note() {
  awk '/^id = "WER-17"/{f=1} f && /^\[\[inv\]\]/{f=0} f' "$ROOT/inv.toml"
}

require_artifacts() {
  [[ -s "$ROOT/docs/TLA_TOTALITY.md" ]] \
    || fail "docs/TLA_TOTALITY.md is missing or empty"
  grep -q "specs/weregild_totality.tla" "$ROOT/docs/TLA_TOTALITY.md" \
    || fail "docs/TLA_TOTALITY.md does not describe specs/weregild_totality.tla"
  [[ -s "$ROOT/proof/tla_totality.json" ]] \
    || fail "proof/tla_totality.json is missing or empty"
  grep -q '"gate": "TLA-TOTALITY"' "$ROOT/proof/tla_totality.json" \
    || fail "proof/tla_totality.json does not name the TLA-TOTALITY gate"
  wer17_note | grep -q "specs/weregild_totality.tla" \
    || fail "inv.toml WER-17 mechanism note does not cite specs/weregild_totality.tla"
  wer17_note | grep -q "tools/tla_totality.sh" \
    || fail "inv.toml WER-17 mechanism note does not cite tools/tla_totality.sh"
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
CONFIGS=("$CFG_DIR"/weregild_totality*.cfg)
if [[ "${#CONFIGS[@]}" -lt 12 ]]; then
  fail "expected at least 12 totality configs, found ${#CONFIGS[@]} (zero work is a failure)"
fi

require_invariant "weregild_totality.cfg"
run_tlc "weregild_totality.cfg" main
main_counts="$(nonzero_work "$WORK/main.log" main)"
[[ "$TLC_RC" -eq 0 ]] \
  || fail "main config exited $TLC_RC (expected 0)" "$WORK/main.log"
grep -q "No error has been found" "$WORK/main.log" \
  || fail "main config found an error (expected no error)" "$WORK/main.log"
echo "tla gate: main                              PASS (states generated/distinct: $main_counts)"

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

check_mutant "weregild_totality-mutant-divzero-guard.cfg" mutant_divzero_guard "mutant-divzero-guard"
check_mutant "weregild_totality-mutant-cast-unchecked.cfg" mutant_cast_unchecked "mutant-cast-unchecked"
check_mutant "weregild_totality-mutant-cycle-inverted-accepted.cfg" mutant_cycle_inverted_accepted "mutant-cycle-inverted-accepted"
check_mutant "weregild_totality-mutant-cycle-overflow-accepted.cfg" mutant_cycle_overflow_accepted "mutant-cycle-overflow-accepted"
check_mutant "weregild_totality-mutant-saturate-wrap.cfg" mutant_saturate_wrap "mutant-saturate-wrap"
check_mutant "weregild_totality-mutant-tiers-unchecked-index.cfg" mutant_tiers_unchecked_index "mutant-tiers-unchecked-index"
check_mutant "weregild_totality-mutant-usage-validate-weak.cfg" mutant_usage_validate_weak "mutant-usage-validate-weak"
check_mutant "weregild_totality-mutant-fx-custom-duplicate.cfg" mutant_fx_custom_duplicate "mutant-fx-custom-duplicate"
check_mutant "weregild_totality-mutant-fx-unwrap-none.cfg" mutant_fx_unwrap_none "mutant-fx-unwrap-none"
check_mutant "weregild_totality-mutant-einvoice-wrong-leap.cfg" mutant_einvoice_wrong_leap "mutant-einvoice-wrong-leap"
check_mutant "weregild_totality-mutant-oracle-non-identity.cfg" mutant_oracle_non_identity "mutant-oracle-non-identity"

echo "tla gate: OK (12 configs, model $MODEL)"
