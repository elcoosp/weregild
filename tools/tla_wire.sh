#!/usr/bin/env bash
# tools/tla_wire.sh — TLC gate for specs/weregild_wire.tla.
#
# Runs seven configs with the pinned sTLA+ TLC (no JVM):
#   main                           WER-15 wire round-trip: decode(encode(x)) = x
#                                  exactly for finite Money, LineItem, Totals,
#                                  Invoice, Book, CreditNote, CreditLedger,
#                                  UsageEvent and AuditEntry records; currency
#                                  mismatch refused; sub-minor digits refused;
#                                  wrong field refused; independent canonical
#                                  oracle agreement: no error;
#   mutant-dropped-field           encoder drops the last field: must fail;
#   mutant-wrong-currency-accepted decoder accepts a mismatched currency: must fail;
#   mutant-subminor-accepted       decoder accepts sub-minor digits: must fail;
#   mutant-reordered-fields        encoder emits fields out of order: must fail;
#   mutant-asymmetry               decoder perturbs the reconstructed record: must fail;
#   mutant-oracle-non-identity     the independent oracle is non-identity: must fail.
#
# TLC binary: $TLC_SH, the vendored tools/tla/tlc.sh first, then tlc.sh on PATH,
#   or ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+ v1.14.0).
# TLC exits 12 on an invariant violation. The gate fails on zero work (no
# configs or no generated states), requires INVARIANT Inv in every config,
# self-tests the zero-work and missing-INVARIANT guards, and requires
# docs/TLA_WIRE.md, proof/tla_wire.json, and the inv.toml WER-15 mechanism
# note citing the model and this gate.
#
# Usage: tools/tla_wire.sh    # exit 0 when expected verdicts all match
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="$ROOT/specs/weregild_wire.tla"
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/weregild-wire-tla.XXXXXX")"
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

wer15_note() {
  awk '/^id = "WER-15"/{f=1} f && /^\[\[inv\]\]/{f=0} f' "$ROOT/inv.toml"
}

require_artifacts() {
  [[ -s "$ROOT/docs/TLA_WIRE.md" ]] \
    || fail "docs/TLA_WIRE.md is missing or empty"
  grep -q "specs/weregild_wire.tla" "$ROOT/docs/TLA_WIRE.md" \
    || fail "docs/TLA_WIRE.md does not describe specs/weregild_wire.tla"
  [[ -s "$ROOT/proof/tla_wire.json" ]] \
    || fail "proof/tla_wire.json is missing or empty"
  grep -q '"gate": "TLA-WIRE"' "$ROOT/proof/tla_wire.json" \
    || fail "proof/tla_wire.json does not name the TLA-WIRE gate"
  wer15_note | grep -q "specs/weregild_wire.tla" \
    || fail "inv.toml WER-15 mechanism note does not cite specs/weregild_wire.tla"
  wer15_note | grep -q "tools/tla_wire.sh" \
    || fail "inv.toml WER-15 mechanism note does not cite tools/tla_wire.sh"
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
CONFIGS=("$CFG_DIR"/weregild_wire*.cfg)
if [[ "${#CONFIGS[@]}" -lt 7 ]]; then
  fail "expected at least 7 wire configs, found ${#CONFIGS[@]} (zero work is a failure)"
fi

require_invariant "weregild_wire.cfg"
run_tlc "weregild_wire.cfg" main
main_counts="$(nonzero_work "$WORK/main.log" main)"
[[ "$TLC_RC" -eq 0 ]] \
  || fail "main config exited $TLC_RC (expected 0)" "$WORK/main.log"
grep -q "No error has been found" "$WORK/main.log" \
  || fail "main config found an error (expected no error)" "$WORK/main.log"
echo "tla gate: main                         PASS (states generated/distinct: $main_counts)"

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

check_mutant "weregild_wire-mutant-dropped-field.cfg" mutant_dropped_field "mutant-dropped-field"
check_mutant "weregild_wire-mutant-wrong-currency-accepted.cfg" mutant_wrong_currency "mutant-wrong-currency-accepted"
check_mutant "weregild_wire-mutant-subminor-accepted.cfg" mutant_subminor "mutant-subminor-accepted"
check_mutant "weregild_wire-mutant-reordered-fields.cfg" mutant_reordered "mutant-reordered-fields"
check_mutant "weregild_wire-mutant-asymmetry.cfg" mutant_asymmetry "mutant-asymmetry"
check_mutant "weregild_wire-mutant-oracle-non-identity.cfg" mutant_oracle "mutant-oracle-non-identity"

echo "tla gate: OK (7 configs, model $MODEL)"
