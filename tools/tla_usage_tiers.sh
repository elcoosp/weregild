#!/usr/bin/env bash
# tools/tla_usage_tiers.sh — TLC gate for specs/weregild_usage_tiers.tla.
#
# Runs nine configs with the pinned sTLA+ TLC (no JVM):
#   main                                usage aggregation and tier rating
#                                       (WER-23): total_between sums exact
#                                       quantities over half-open [from, to),
#                                       graduated tiers price each slice at
#                                       its own unit price, volume mode prices
#                                       the whole quantity at the reached
#                                       tier, no boundary double count, and
#                                       every result agrees with an independent
#                                       aggregation/rating oracle: no error;
#   mutant-double-count-boundary        the window includes events at at = to:
#                                       must fail;
#   mutant-missing-last-event           the last ledger event is dropped:
#                                       must fail;
#   mutant-flat-rate                    graduated mode prices the whole
#                                       quantity at the first tier price:
#                                       must fail;
#   mutant-graduated-wrong-tier         graduated slices use the next tier's
#                                       unit price: must fail;
#   mutant-volume-uses-graduated        volume mode prices graduated slices:
#                                       must fail;
#   mutant-graduated-gap                the first finite tier slices one unit
#                                       short into the next tier: must fail
#                                       only via OracleAgreement;
#   mutant-drop-duplicate-timestamp     an event whose timestamp matches the
#                                       previous event is dropped: must fail
#                                       (invisible on the previous ledger);
#   mutant-oracle-non-identity          the independent oracle window sum is
#                                       off by one: must fail.
#
# TLC binary: $TLC_SH, the vendored tools/tla/tlc.sh first, then tlc.sh on
#   PATH, or ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+
#   v1.14.0).
# TLC exits 12 on an invariant violation. The gate fails on zero work (no
# configs or no generated states), requires INVARIANT Inv in every config,
# self-tests the zero-work and missing-INVARIANT guards, and requires
# docs/TLA_USAGE_TIERS.md, proof/tla_usage_tiers.json, and the inv.toml
# WER-23 mechanism note citing the model and this gate. It also checks that
# the ORACLE-BEGIN/ORACLE-END block calls no implementation symbol (and that
# the check rejects a leaking oracle), and self-tests that OracleAgreement is
# load-bearing: the graduated-gap mutant fails with the clause and escapes
# (exit 0, No error has been found) when the clause is removed from Inv.
#
# Usage: tools/tla_usage_tiers.sh    # exit 0 when expected verdicts all match
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="$ROOT/specs/weregild_usage_tiers.tla"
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/weregild-usage-tiers-tla.XXXXXX")"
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

wer23_note() {
  awk '/^id = "WER-23"/{f=1} f && /^\[\[inv\]\]/{f=0} f' "$ROOT/inv.toml"
}

require_artifacts() {
  [[ -s "$ROOT/docs/TLA_USAGE_TIERS.md" ]] \
    || fail "docs/TLA_USAGE_TIERS.md is missing or empty"
  grep -q "specs/weregild_usage_tiers.tla" "$ROOT/docs/TLA_USAGE_TIERS.md" \
    || fail "docs/TLA_USAGE_TIERS.md does not describe specs/weregild_usage_tiers.tla"
  [[ -s "$ROOT/proof/tla_usage_tiers.json" ]] \
    || fail "proof/tla_usage_tiers.json is missing or empty"
  grep -q '"gate": "TLA-USAGE-TIERS"' "$ROOT/proof/tla_usage_tiers.json" \
    || fail "proof/tla_usage_tiers.json does not name the TLA-USAGE-TIERS gate"
  wer23_note | grep -q "specs/weregild_usage_tiers.tla" \
    || fail "inv.toml WER-23 mechanism note does not cite specs/weregild_usage_tiers.tla"
  wer23_note | grep -q "tools/tla_usage_tiers.sh" \
    || fail "inv.toml WER-23 mechanism note does not cite tools/tla_usage_tiers.sh"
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

ORACLE_FORBIDDEN="ImplFold ImplWindowSum ImplPrice GradLinesRec ImplGraduatedLines VolTierImpl ImplVolumeLines LinesSumRec LinesSum SliceSumRec SliceTotal Eval TypeOk SumExact NoDoubleCount BoundaryFromIncluded BoundaryIncrement EmptyWindowZero QuantityNonNegative GraduatedSlices VolumePricing TotalIsLineSum OracleAgreement Inv DoubleCountBoundary MissingLastEvent FlatRate GraduatedWrongTier VolumeUsesGraduated GraduatedGap DropDuplicateTimestamp"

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
  for need in OSelected OracleSel OracleIndexSum OracleWindowSum OReachedTier OracleUnitSum OracleGraduatedTotal OracleVolumeTotal OracleOk; do
    printf '%s\n' "$body" | grep -qw "$need" \
      || fail "$label oracle lacks its own $need"
  done
}

selftest_oracle() {
  check_oracle_independence "$MODEL" model
  {
    echo 'ORACLE-BEGIN'
    echo 'Leak == ImplWindowSum(0, 1)'
    echo 'ORACLE-END'
  } > "$WORK/oracle-leak.tla"
  if ( check_oracle_independence "$WORK/oracle-leak.tla" leak ) >/dev/null 2>&1; then
    fail "oracle-independence guard did not fail on an oracle that calls the implementation"
  fi

  # The graduated-gap defect is caught only by OracleAgreement.
  run_tlc "weregild_usage_tiers-mutant-graduated-gap.cfg" selftest_oracle_only
  nonzero_work "$WORK/selftest_oracle_only.log" selftest_oracle_only >/dev/null
  if [[ "$TLC_RC" -ne 12 ]] \
    || ! grep -q "Error: Invariant Inv is violated" "$WORK/selftest_oracle_only.log"; then
    fail "oracle-only graduated-gap mutant did not fail (oracle clause not load-bearing)" \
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
    "weregild_usage_tiers-mutant-graduated-gap.cfg" selftest_oracle_less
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
CONFIGS=("$CFG_DIR"/weregild_usage_tiers*.cfg)
if [[ "${#CONFIGS[@]}" -lt 9 ]]; then
  fail "expected at least 9 usage-tiers configs, found ${#CONFIGS[@]} (zero work is a failure)"
fi

require_invariant "weregild_usage_tiers.cfg"
selftest_oracle
run_tlc "weregild_usage_tiers.cfg" main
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

check_mutant "weregild_usage_tiers-mutant-double-count-boundary.cfg" mutant_double_count_boundary "mutant-double-count-boundary"
check_mutant "weregild_usage_tiers-mutant-missing-last-event.cfg" mutant_missing_last_event "mutant-missing-last-event"
check_mutant "weregild_usage_tiers-mutant-flat-rate.cfg" mutant_flat_rate "mutant-flat-rate"
check_mutant "weregild_usage_tiers-mutant-graduated-wrong-tier.cfg" mutant_graduated_wrong_tier "mutant-graduated-wrong-tier"
check_mutant "weregild_usage_tiers-mutant-volume-uses-graduated.cfg" mutant_volume_uses_graduated "mutant-volume-uses-graduated"
check_mutant "weregild_usage_tiers-mutant-graduated-gap.cfg" mutant_graduated_gap "mutant-graduated-gap"
check_mutant "weregild_usage_tiers-mutant-drop-duplicate-timestamp.cfg" mutant_drop_duplicate_timestamp "mutant-drop-duplicate-timestamp"
check_mutant "weregild_usage_tiers-mutant-oracle-non-identity.cfg" mutant_oracle_non_identity "mutant-oracle-non-identity"

echo "tla gate: OK (9 configs, model $MODEL)"
