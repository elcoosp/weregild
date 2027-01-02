#!/usr/bin/env bash
# tools/tla_cycle.sh — TLC gate for specs/weregild_cycle.tla.
#
# Runs nine configs with the pinned sTLA+ TLC (no JVM):
#   main                              cycle days/overlap/contains against a
#                                     structurally independent geometry oracle,
#                                     saturation on extreme literals and the
#                                     allowed subscription status transitions:
#                                     no error;
#   mutant-days-off-by-one            days adds one day: must fail;
#   mutant-overlap-inverted           disjoint cycles report a value and
#                                     overlapping cycles report zero: must fail;
#   mutant-contains-wrong             contains includes end_day and excludes
#                                     start_day: must fail;
#   mutant-saturate-wrap              saturation wraps instead of clamping: must fail;
#   mutant-wrong-target               activate and cancel swap targets: must fail;
#   mutant-noop-cancel                cancel leaves the prior status unchanged: must fail;
#   mutant-newvalid-too-strict        Cycle.new rejects zero-length and full-span
#                                     cycles (every other invariant holds, so
#                                     only oracle agreement catches it; the
#                                     previous model missed it): must fail;
#   mutant-oracle-non-identity        the day oracle is off by one: must fail.
#
# TLC binary: $TLC_SH, the vendored tools/tla/tlc.sh first, then tlc.sh on PATH,
#   or ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+ v1.14.0).
# TLC exits 12 on an invariant violation. The gate fails on zero work, requires
# INVARIANT Inv in every config, self-tests the zero-work and missing-INVARIANT
# guards, checks that the marked ORACLE block calls no implementation symbol and
# uses no subtraction, quotient or remainder, self-tests that the
# oracle-independence guard rejects a leaking oracle, and self-tests that
# OracleAgreement is load-bearing: the newvalid-too-strict mutant fails with the
# clause and passes when the clause is removed from Inv. It also requires
# docs/TLA_CYCLE.md, proof/tla_cycle.json and the inv.toml WER-24 mechanism note
# citing the model and this gate.
#
# Usage: tools/tla_cycle.sh    # exit 0 when expected verdicts all match
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="$ROOT/specs/weregild_cycle.tla"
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/weregild-cycle-tla.XXXXXX")"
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

ORACLE_FORBIDDEN="ImplDays ImplSatSub ImplOverlap ImplContains ImplNext Clamp Wrap NewValid Cycles CycleCases OverlapCases StatusCases Cases D Commands Statuses TypeOk Inv DaysInclusiveExclusive DaysBounds OverlapRange OverlapSymmetry OverlapDisjointZero SaturationBound SaturationExact ExtremesSaturate AllowedTransitionsOnly CommandTargets StatusProgression ValidOracleAgreement DaysOracleAgreement ContainsOracleAgreement OverlapOracleAgreement OracleAgreement"

oracle_block() { # <model file>
  awk '$0 == "(* ORACLE-BEGIN *)"{f=1;next} $0 == "(* ORACLE-END *)"{f=0} f' "$1"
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
  if printf '%s\n' "$body" | grep -qF '\div'; then
    fail "$label oracle is not structurally independent: uses quotient division"
  fi
  if printf '%s\n' "$body" | grep -qF '%'; then
    fail "$label oracle is not structurally independent: uses remainder modulo"
  fi
  if printf '%s\n' "$body" | grep -qE '([[:alnum:]_)]|})[[:space:]]*-|-[[:space:]]*[[:alnum:]_(]'; then
    fail "$label oracle is not structurally independent: uses subtraction"
  fi
  for need in ODayWalk ODaySet OValid ODaysVal OContainsVal OOverlapVal OStatuses OracleTransitions OracleNext; do
    printf '%s\n' "$body" | grep -qw "$need" \
      || fail "$label oracle lacks its own $need"
  done
}

selftest_oracle() {
  check_oracle_independence "$MODEL" model
  {
    echo '(* ORACLE-BEGIN *)'
    echo 'Leak == ImplDays([start_day |-> 0, end_day |-> 1])'
    echo '(* ORACLE-END *)'
  } > "$WORK/oracle-leak.tla"
  if ( check_oracle_independence "$WORK/oracle-leak.tla" leak ) >/dev/null 2>&1; then
    fail "oracle-independence guard did not fail on an oracle that calls the implementation"
  fi
  {
    echo '(* ORACLE-BEGIN *)'
    echo 'Leak == { c \in Cycles : c.end_day - c.start_day = 0 }'
    echo '(* ORACLE-END *)'
  } > "$WORK/oracle-sub-leak.tla"
  if ( check_oracle_independence "$WORK/oracle-sub-leak.tla" subleak ) >/dev/null 2>&1; then
    fail "oracle-independence guard did not fail on an oracle that uses subtraction"
  fi

  # The acceptance defect is caught only by ValidOracleAgreement inside OracleAgreement.
  run_tlc "weregild_cycle-mutant-newvalid-too-strict.cfg" selftest_oracle_only
  nonzero_work "$WORK/selftest_oracle_only.log" selftest_oracle_only >/dev/null
  if [[ "$TLC_RC" -ne 12 ]] \
    || ! grep -q "Error: Invariant Inv is violated" "$WORK/selftest_oracle_only.log"; then
    fail "oracle-only newvalid-too-strict mutant did not fail (oracle clause not load-bearing)" \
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
    "weregild_cycle-mutant-newvalid-too-strict.cfg" selftest_oracle_less
  nonzero_work "$WORK/selftest_oracle_less.log" selftest_oracle_less >/dev/null
  if [[ "$TLC_RC" -ne 0 ]] \
    || ! grep -q "No error has been found" "$WORK/selftest_oracle_less.log"; then
    fail "removing the OracleAgreement clause did not lose sensitivity" \
      "$WORK/selftest_oracle_less.log"
  fi
  echo "tla gate: self-test oracle independence and load-bearing PASS"
}

wer24_note() {
  awk '/^id = "WER-24"/{f=1} f && /^\[\[inv\]\]/{f=0} f' "$ROOT/inv.toml"
}

require_artifacts() {
  [[ -s "$ROOT/docs/TLA_CYCLE.md" ]] \
    || fail "docs/TLA_CYCLE.md is missing or empty"
  grep -q "specs/weregild_cycle.tla" "$ROOT/docs/TLA_CYCLE.md" \
    || fail "docs/TLA_CYCLE.md does not describe specs/weregild_cycle.tla"
  [[ -s "$ROOT/proof/tla_cycle.json" ]] \
    || fail "proof/tla_cycle.json is missing or empty"
  grep -q '"gate": "TLA-CYCLE"' "$ROOT/proof/tla_cycle.json" \
    || fail "proof/tla_cycle.json does not name the TLA-CYCLE gate"
  wer24_note | grep -q "specs/weregild_cycle.tla" \
    || fail "inv.toml WER-24 mechanism note does not cite specs/weregild_cycle.tla"
  wer24_note | grep -q "tools/tla_cycle.sh" \
    || fail "inv.toml WER-24 mechanism note does not cite tools/tla_cycle.sh"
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
selftest_oracle

shopt -s nullglob
CONFIGS=("$CFG_DIR"/weregild_cycle*.cfg)
if [[ "${#CONFIGS[@]}" -lt 9 ]]; then
  fail "expected at least 9 cycle configs, found ${#CONFIGS[@]} (zero work is a failure)"
fi

require_invariant "weregild_cycle.cfg"
run_tlc "weregild_cycle.cfg" main
main_counts="$(nonzero_work "$WORK/main.log" main)"
[[ "$TLC_RC" -eq 0 ]] \
  || fail "main config exited $TLC_RC (expected 0)" "$WORK/main.log"
grep -q "No error has been found" "$WORK/main.log" \
  || fail "main config found an error (expected no error)" "$WORK/main.log"
echo "tla gate: main                      PASS (states generated/distinct: $main_counts)"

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

check_mutant "weregild_cycle-mutant-days-off-by-one.cfg" mutant_days_off_by_one "mutant-days-off-by-one"
check_mutant "weregild_cycle-mutant-overlap-inverted.cfg" mutant_overlap_inverted "mutant-overlap-inverted"
check_mutant "weregild_cycle-mutant-contains-wrong.cfg" mutant_contains_wrong "mutant-contains-wrong"
check_mutant "weregild_cycle-mutant-saturate-wrap.cfg" mutant_saturate_wrap "mutant-saturate-wrap"
check_mutant "weregild_cycle-mutant-wrong-target.cfg" mutant_wrong_target "mutant-wrong-target"
check_mutant "weregild_cycle-mutant-noop-cancel.cfg" mutant_noop_cancel "mutant-noop-cancel"
check_mutant "weregild_cycle-mutant-newvalid-too-strict.cfg" mutant_newvalid_too_strict "mutant-newvalid-too-strict"
check_mutant "weregild_cycle-mutant-oracle-non-identity.cfg" mutant_oracle_non_identity "mutant-oracle-non-identity"

echo "tla gate: OK (9 configs, model $MODEL)"
