#!/usr/bin/env bash
# tools/tla_allocation.sh — TLC gate for specs/weregild_allocation.tla.
#
# Runs ten configs with the pinned sTLA+ TLC (no JVM):
#   main                              largest-remainder conservation, floor/ceil
#                                     bounds, non-negativity and oracle
#                                     agreement: no error;
#   mutant-round-down                 allocate every floor and drop the leftover: must fail;
#   mutant-ceil                       allocate ceil instead of floor: must fail;
#   mutant-lost-remainder             distribute leftover-1 units: must fail;
#   mutant-tiebreak-reverse           break remainder ties toward the later index: must fail;
#   mutant-extra-first                give the whole leftover to index 1: must fail;
#   mutant-negative                   subtract one unit from index 1: must fail;
#   mutant-complement-remainder       rank shares by the complement remainder: must fail;
#   mutant-weight-cap                 clamp every weight above 3 to 3: must fail
#                                     only via OracleAgreement (invisible on the
#                                     previous 0..3 weight domain);
#   mutant-oracle-non-identity        the independent oracle adds one unit to index 1: must fail.
#
# TLC binary: $TLC_SH, the vendored tools/tla/tlc.sh first, then tlc.sh on PATH,
#   or ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+ v1.14.0).
# TLC exits 12 on an invariant violation. The gate fails on zero work, requires
# INVARIANT Inv in every config, docs/TLA_ALLOCATION.md, proof/tla_allocation.json,
# and the inv.toml WER-07 mechanism note citing the model and this gate. It also
# self-tests the zero-work and missing-INVARIANT guards, checks that the
# ORACLE-BEGIN/ORACLE-END blocks call no implementation symbol (and that the
# check rejects a leaking oracle), and self-tests that OracleAgreement is
# load-bearing: the weight-cap mutant fails with the clause and escapes when
# the clause is removed from Inv.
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

run_tlc_model() { # <model> <cfg> <name> -> writes $WORK/<name>.log, sets TLC_RC
  local model="$1" cfg="$2" name="$3"
  local dir="$WORK/model-$name" specname
  specname="$(basename "$MODEL")"
  mkdir -p "$dir"
  cp "$model" "$dir/$specname"
  cp "$CFG_DIR/$cfg" "$dir/$cfg"
  TLC_RC=0
  if [[ -n "$TLC_SH" ]]; then
    (cd "$dir" && "$TLC_SH" "$specname" "$cfg" -- -metadir "$dir/meta" -workers 4 > "$WORK/$name.log" 2>&1) || TLC_RC=$?
  else
    (cd "$dir" && "$STLA_BIN" tlc -config "$cfg" -metadir "$dir/meta" -workers 4 "$specname" > "$WORK/$name.log" 2>&1) || TLC_RC=$?
  fi
}

ORACLE_FORBIDDEN="SumRange EffWeight EffVec TotalWeight FloorOf RemainderOf SumFloor Leftover Outranks SelectSet SelectedCount LargestRemainderAlloc CeilAlloc ExtraFirstAlloc NegativeAllocVec ComputeAlloc SumAlloc Conservation FloorOrCeil NoNegative OracleAgreement Budgets WeightVecs"

oracle_block() { # <model file>
  awk '/ORACLE-BEGIN/{f=1;next} /ORACLE-END/{f=0} f' "$1"
}

oracle_block_code() { # <model file> -> comment-stripped oracle code
  oracle_block "$1" | perl -0777 -pe 's/\(\*.*?\*\)//gs'
}

check_oracle_independence() { # <model file> <label>
  local model="$1" label="$2" body sym
  body="$(oracle_block_code "$model")"
  [[ -n "$body" ]] || fail "$label has no ORACLE-BEGIN/ORACLE-END block"
  for sym in $ORACLE_FORBIDDEN; do
    if printf '%s\n' "$body" | grep -qw "$sym"; then
      fail "$label oracle is not structurally independent: calls $sym"
    fi
  done
  for need in OSumUpTo OTotalW OFloorVec ORemVec OLeftOver ORanks OracleAlloc OracleOk; do
    printf '%s\n' "$body" | grep -qw "$need" \
      || fail "$label oracle lacks its own $need"
  done
}

selftest_oracle() {
  check_oracle_independence "$MODEL" model
  {
    echo 'ORACLE-BEGIN'
    echo 'Leak == EffWeight(w, 1)'
    echo 'ORACLE-END'
  } > "$WORK/oracle-leak.tla"
  if ( check_oracle_independence "$WORK/oracle-leak.tla" leak ) >/dev/null 2>&1; then
    fail "oracle-independence guard did not fail on an oracle that calls the implementation"
  fi

  # The weight-cap defect is caught only by OracleAgreement.
  run_tlc "weregild_allocation-mutant-weight-cap.cfg" selftest_oracle_only
  nonzero_work "$WORK/selftest_oracle_only.log" selftest_oracle_only >/dev/null
  if [[ "$TLC_RC" -ne 12 ]] \
    || ! grep -q "Error: Invariant Inv is violated" "$WORK/selftest_oracle_only.log"; then
    fail "oracle-only weight-cap mutant did not fail (oracle clause not load-bearing)" \
      "$WORK/selftest_oracle_only.log"
  fi

  # Removing OracleAgreement from Inv must lose that sensitivity.
  grep -q 'oracle-load-bearing-clause' "$MODEL" \
    || fail "model lacks the oracle-load-bearing-clause marker"
  awk '/oracle-load-bearing-clause/{getline; next} {print}' "$MODEL" \
    > "$WORK/oracle-less.tla"
  if grep -qE '^[[:space:]]*/\\ OracleAgreement[[:space:]]*$' "$WORK/oracle-less.tla"; then
    fail "failed to remove the OracleAgreement clause from Inv"
  fi
  run_tlc_model "$WORK/oracle-less.tla" \
    "weregild_allocation-mutant-weight-cap.cfg" selftest_oracle_less
  nonzero_work "$WORK/selftest_oracle_less.log" selftest_oracle_less >/dev/null
  if [[ "$TLC_RC" -ne 0 ]] \
    || ! grep -q "No error has been found" "$WORK/selftest_oracle_less.log"; then
    fail "removing the OracleAgreement clause did not lose sensitivity" \
      "$WORK/selftest_oracle_less.log"
  fi
  echo "tla gate: self-test oracle independence and load-bearing PASS"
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
CONFIGS=("$CFG_DIR"/weregild_allocation*.cfg)
if [[ "${#CONFIGS[@]}" -lt 10 ]]; then
  fail "expected at least 10 allocation configs, found ${#CONFIGS[@]} (zero work is a failure)"
fi

require_invariant "weregild_allocation.cfg"
selftest_oracle
run_tlc "weregild_allocation.cfg" main
main_counts="$(nonzero_work "$WORK/main.log" main)"
[[ "$TLC_RC" -eq 0 ]] \
  || fail "main config exited $TLC_RC (expected 0)" "$WORK/main.log"
grep -q "No error has been found" "$WORK/main.log" \
  || fail "main config found an error (expected no error)" "$WORK/main.log"
echo "tla gate: main                       PASS (states generated/distinct: $main_counts)"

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

check_mutant "weregild_allocation-mutant-round-down.cfg" mutant_round_down "mutant-round-down"
check_mutant "weregild_allocation-mutant-ceil.cfg" mutant_ceil "mutant-ceil"
check_mutant "weregild_allocation-mutant-lost-remainder.cfg" mutant_lost_remainder "mutant-lost-remainder"
check_mutant "weregild_allocation-mutant-tiebreak-reverse.cfg" mutant_tiebreak_reverse "mutant-tiebreak-reverse"
check_mutant "weregild_allocation-mutant-extra-first.cfg" mutant_extra_first "mutant-extra-first"
check_mutant "weregild_allocation-mutant-negative.cfg" mutant_negative "mutant-negative"
check_mutant "weregild_allocation-mutant-complement-remainder.cfg" mutant_complement_remainder "mutant-complement-remainder"
check_mutant "weregild_allocation-mutant-weight-cap.cfg" mutant_weight_cap "mutant-weight-cap"
check_mutant "weregild_allocation-mutant-oracle-non-identity.cfg" mutant_oracle_non_identity "mutant-oracle-non-identity"

echo "tla gate: OK (10 configs, model $MODEL)"
