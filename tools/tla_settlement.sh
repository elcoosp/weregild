#!/usr/bin/env bash
# tools/tla_settlement.sh — TLC gate for specs/weregild_settlement.tla.
#
# Runs six configs with the pinned sTLA+ TLC (no JVM):
#   main                          settlement and refund guards, balance bounds
#                                 and oracle agreement: no error;
#   mutant-over-settle            apply a payment without the outstanding cap:
#                                 must fail;
#   mutant-over-refund            refund more than was paid: must fail;
#   mutant-ignore-reference       ignore the named reference (always cascade
#                                 from invoice 1): bounds hold, only oracle
#                                 agreement catches it: must fail;
#   mutant-wrong-cascade-order    cascade invoices 2 then 1: bounds hold, only
#                                 oracle agreement catches it: must fail;
#   mutant-drop-remainder         stop cascading after invoice 1: bounds hold,
#                                 only oracle agreement catches it: must fail.
#
# TLC binary: $TLC_SH, the vendored tools/tla/tlc.sh first, then tlc.sh on PATH,
#   or ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+ v1.14.0).
# TLC exits 12 on an invariant violation. The gate fails on zero work (no configs
# or no generated states), requires INVARIANT Inv in every config, self-tests the
# zero-work and missing-INVARIANT guards, checks that the marked ORACLE block
# calls no implementation symbol and uses neither \div nor %, self-tests that
# the oracle-independence guard rejects a doctored oracle, and self-tests that
# OracleAgreement is load-bearing: the ignore-reference mutant fails with the
# clause and passes once the clause is removed from Inv. It also requires
# docs/TLA_SETTLEMENT.md, proof/tla_settlement.json and the inv.toml WER-34
# mechanism note citing the model and this gate.
#
# Usage: tools/tla_settlement.sh    # exit 0 when expected verdicts all match
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="$ROOT/specs/weregild_settlement.tla"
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/weregild-settlement-tla.XXXXXX")"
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

ORACLE_FORBIDDEN="Gross ApplyTo Outstanding ImplFirst ImplAfterPay ImplAfterRefund Next Init Spec TypeOk Bound TotalBound Inv OracleAgreement Invoices Payments Refunds Refs MaxOps AllowOverSettle AllowOverRefund IgnoreReference WrongCascadeOrder DropRemainder paid oPaid ops"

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
  for need in OInv OGross1 OGross2 OGross ORoom OTake OPayStep OAfterPay OAfterRefund OAgrees; do
    printf '%s\n' "$body" | grep -qw "$need" \
      || fail "$label oracle lacks its own $need"
  done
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

selftest_oracle() {
  check_oracle_independence "$MODEL" model

  # Doctoring the oracle with an implementation call must trip the guard.
  perl -pe 's/^OGross1 == 4$/OGross1 == Gross(1)/' "$MODEL" > "$WORK/doctored.tla"
  if grep -q '^OGross1 == Gross(1)$' "$WORK/doctored.tla"; then
    if ( check_oracle_independence "$WORK/doctored.tla" doctored ) >/dev/null 2>&1; then
      fail "oracle-independence guard did not fail on a doctored oracle"
    fi
  else
    fail "failed to doctor the oracle for the independence self-test"
  fi

  # The ignore-reference defect is caught only by OracleAgreement.
  run_tlc "weregild_settlement-mutant-ignore-reference.cfg" selftest_oracle_only
  nonzero_work "$WORK/selftest_oracle_only.log" selftest_oracle_only >/dev/null
  if [[ "$TLC_RC" -ne 12 ]] \
    || ! grep -q "Error: Invariant Inv is violated" "$WORK/selftest_oracle_only.log"; then
    fail "oracle-only ignore-reference mutant did not fail (oracle clause not load-bearing)" \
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
    "weregild_settlement-mutant-ignore-reference.cfg" selftest_oracle_less
  nonzero_work "$WORK/selftest_oracle_less.log" selftest_oracle_less >/dev/null
  if [[ "$TLC_RC" -ne 0 ]] \
    || ! grep -q "No error has been found" "$WORK/selftest_oracle_less.log"; then
    fail "removing the OracleAgreement clause did not lose sensitivity" \
      "$WORK/selftest_oracle_less.log"
  fi
  echo "tla gate: self-test oracle independence and load-bearing PASS"
}

wer34_note() {
  awk '/^id = "WER-34"/{f=1} f && /^\[\[inv\]\]/{f=0} f' "$ROOT/inv.toml"
}

require_artifacts() {
  [[ -s "$ROOT/docs/TLA_SETTLEMENT.md" ]] \
    || fail "docs/TLA_SETTLEMENT.md is missing or empty"
  grep -q "specs/weregild_settlement.tla" "$ROOT/docs/TLA_SETTLEMENT.md" \
    || fail "docs/TLA_SETTLEMENT.md does not describe specs/weregild_settlement.tla"
  [[ -s "$ROOT/proof/tla_settlement.json" ]] \
    || fail "proof/tla_settlement.json is missing or empty"
  grep -q '"gate": "TLA-SETTLEMENT"' "$ROOT/proof/tla_settlement.json" \
    || fail "proof/tla_settlement.json does not name the TLA-SETTLEMENT gate"
  wer34_note | grep -q "specs/weregild_settlement.tla" \
    || fail "inv.toml WER-34 mechanism note does not cite specs/weregild_settlement.tla"
  wer34_note | grep -q "tools/tla_settlement.sh" \
    || fail "inv.toml WER-34 mechanism note does not cite tools/tla_settlement.sh"
}

require_artifacts
selftest_guards
selftest_oracle

shopt -s nullglob
CONFIGS=("$CFG_DIR"/weregild_settlement*.cfg)
if [[ "${#CONFIGS[@]}" -lt 6 ]]; then
  fail "expected at least 6 settlement configs, found ${#CONFIGS[@]} (zero work is a failure)"
fi

require_invariant "weregild_settlement.cfg"
run_tlc "weregild_settlement.cfg" main
main_counts="$(nonzero_work "$WORK/main.log" main)"
[[ "$TLC_RC" -eq 0 ]] \
  || fail "main config exited $TLC_RC (expected 0)" "$WORK/main.log"
grep -q "No error has been found" "$WORK/main.log" \
  || fail "main config found an error (expected no error)" "$WORK/main.log"
echo "tla gate: main                        PASS (states generated/distinct: $main_counts)"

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

check_mutant "weregild_settlement-mutant-over-settle.cfg" mutant_over_settle "mutant-over-settle"
check_mutant "weregild_settlement-mutant-over-refund.cfg" mutant_over_refund "mutant-over-refund"
check_mutant "weregild_settlement-mutant-ignore-reference.cfg" mutant_ignore_reference "mutant-ignore-reference"
check_mutant "weregild_settlement-mutant-wrong-cascade-order.cfg" mutant_wrong_cascade_order "mutant-wrong-cascade-order"
check_mutant "weregild_settlement-mutant-drop-remainder.cfg" mutant_drop_remainder "mutant-drop-remainder"

echo "tla gate: OK (6 configs, model $MODEL)"
