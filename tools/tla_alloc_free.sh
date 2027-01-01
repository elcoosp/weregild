#!/usr/bin/env bash
# tools/tla_alloc_free.sh — TLC gate for specs/weregild_alloc_free.tla.
#
# Runs eleven configs with the pinned sTLA+ TLC (no JVM):
#   main                                       allocation-free hot path (WER-20): money
#                                              add/sub/mul/div/compare and tax_on
#                                              perform zero heap allocations, agree
#                                              with an independent hot-path oracle,
#                                              refuse overflow and DivByZero, and
#                                              return exact rounded results: no error;
#   mutant-add-alloc                           add allocates on the a+b = 0
#                                              cancellation branch: must fail;
#   mutant-sub-alloc                           sub allocates on the overflow branch:
#                                              must fail;
#   mutant-mul-alloc                           mul allocates on an exact half tie:
#                                              must fail;
#   mutant-div-alloc                           div allocates on the zero-divisor
#                                              branch: must fail;
#   mutant-cmp-alloc                           compare allocates when operands are
#                                              equal: must fail;
#   mutant-tax-alloc                           tax_on allocates when the rate is
#                                              zero: must fail;
#   mutant-mul-tie-wrong                       a half tie rounds away from zero:
#                                              must fail;
#   mutant-tax-scale-wrong                     tax_on divides by 100 instead of
#                                              10000: must fail;
#   mutant-divzero-accepted                    a zero divisor is accepted: must fail;
#   mutant-oracle-non-identity                 the independent oracle reports one
#                                              allocation: must fail.
#
# TLC binary: $TLC_SH, the vendored tools/tla/tlc.sh first, then tlc.sh on PATH,
#   or ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+ v1.14.0).
# TLC exits 12 on an invariant violation. The gate fails on zero work (no
# configs or no generated states), requires INVARIANT Inv in every config,
# self-tests the zero-work and missing-INVARIANT guards, and requires
# docs/TLA_ALLOC_FREE.md, proof/tla_alloc_free.json, and the inv.toml
# WER-20 mechanism note citing the model and this gate.
#
# Usage: tools/tla_alloc_free.sh    # exit 0 when expected verdicts all match
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="$ROOT/specs/weregild_alloc_free.tla"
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/weregild-alloc-free-tla.XXXXXX")"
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

wer20_note() {
  awk '/^id = "WER-20"/{f=1} f && /^\[\[inv\]\]/{f=0} f' "$ROOT/inv.toml"
}

require_artifacts() {
  [[ -s "$ROOT/docs/TLA_ALLOC_FREE.md" ]] \
    || fail "docs/TLA_ALLOC_FREE.md is missing or empty"
  grep -q "specs/weregild_alloc_free.tla" "$ROOT/docs/TLA_ALLOC_FREE.md" \
    || fail "docs/TLA_ALLOC_FREE.md does not describe specs/weregild_alloc_free.tla"
  [[ -s "$ROOT/proof/tla_alloc_free.json" ]] \
    || fail "proof/tla_alloc_free.json is missing or empty"
  grep -q '"gate": "TLA-ALLOC-FREE"' "$ROOT/proof/tla_alloc_free.json" \
    || fail "proof/tla_alloc_free.json does not name the TLA-ALLOC-FREE gate"
  wer20_note | grep -q "specs/weregild_alloc_free.tla" \
    || fail "inv.toml WER-20 mechanism note does not cite specs/weregild_alloc_free.tla"
  wer20_note | grep -q "tools/tla_alloc_free.sh" \
    || fail "inv.toml WER-20 mechanism note does not cite tools/tla_alloc_free.sh"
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
CONFIGS=("$CFG_DIR"/weregild_alloc_free*.cfg)
if [[ "${#CONFIGS[@]}" -lt 11 ]]; then
  fail "expected at least 11 alloc-free configs, found ${#CONFIGS[@]} (zero work is a failure)"
fi

require_invariant "weregild_alloc_free.cfg"
run_tlc "weregild_alloc_free.cfg" main
main_counts="$(nonzero_work "$WORK/main.log" main)"
[[ "$TLC_RC" -eq 0 ]] \
  || fail "main config exited $TLC_RC (expected 0)" "$WORK/main.log"
grep -q "No error has been found" "$WORK/main.log" \
  || fail "main config found an error (expected no error)" "$WORK/main.log"
echo "tla gate: main                             PASS (states generated/distinct: $main_counts)"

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

check_mutant "weregild_alloc_free-mutant-add-alloc.cfg" mutant_add_alloc "mutant-add-alloc"
check_mutant "weregild_alloc_free-mutant-sub-alloc.cfg" mutant_sub_alloc "mutant-sub-alloc"
check_mutant "weregild_alloc_free-mutant-mul-alloc.cfg" mutant_mul_alloc "mutant-mul-alloc"
check_mutant "weregild_alloc_free-mutant-div-alloc.cfg" mutant_div_alloc "mutant-div-alloc"
check_mutant "weregild_alloc_free-mutant-cmp-alloc.cfg" mutant_cmp_alloc "mutant-cmp-alloc"
check_mutant "weregild_alloc_free-mutant-tax-alloc.cfg" mutant_tax_alloc "mutant-tax-alloc"
check_mutant "weregild_alloc_free-mutant-mul-tie-wrong.cfg" mutant_mul_tie_wrong "mutant-mul-tie-wrong"
check_mutant "weregild_alloc_free-mutant-tax-scale-wrong.cfg" mutant_tax_scale_wrong "mutant-tax-scale-wrong"
check_mutant "weregild_alloc_free-mutant-divzero-accepted.cfg" mutant_divzero_accepted "mutant-divzero-accepted"
check_mutant "weregild_alloc_free-mutant-oracle-non-identity.cfg" mutant_oracle_non_identity "mutant-oracle-non-identity"

echo "tla gate: OK (11 configs, model $MODEL)"
