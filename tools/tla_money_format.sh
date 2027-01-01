#!/usr/bin/env bash
# tools/tla_money_format.sh — TLC gate for specs/weregild_money_format.tla.
#
# Runs seven configs with the pinned sTLA+ TLC (no JVM):
#   main                                  locale money formatting (WER-21)
#                                         over finite locales, three
#                                         currencies (JPY 0, EUR 2, KWD 3) and
#                                         eight amounts: exact minor-unit
#                                         fraction digits, locale grouping and
#                                         decimal placement, deterministic
#                                         output, fallback to Money.format on
#                                         an unparseable tag, no rounding, and
#                                         output re-parse against an independent
#                                         oracle: no error;
#   mutant-wrong-digits                   rendered digits are shifted by one:
#                                         must fail;
#   mutant-bad-grouping                   grouping inserts separators every two
#                                         digits: must fail;
#   mutant-no-fallback                    an unparseable tag renders through the
#                                         root style instead of Money.format:
#                                         must fail;
#   mutant-rounding-format                the glotte path rounds the amount to
#                                         whole units: must fail;
#   mutant-wrong-currency-symbol          the currency code is rendered as USD:
#                                         must fail;
#   mutant-oracle-non-identity            the independent oracle appends a
#                                         marker token: must fail.
#
# TLC binary: $TLC_SH, the vendored tools/tla/tlc.sh first, then tlc.sh on PATH,
#   or ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+ v1.14.0).
# TLC exits 12 on an invariant violation. The gate fails on zero work (no
# configs or no generated states), requires INVARIANT Inv in every config,
# self-tests the zero-work and missing-INVARIANT guards, and requires
# docs/TLA_MONEY_FORMAT.md, proof/tla_money_format.json, and the inv.toml
# WER-21 mechanism note citing the model and this gate.
#
# Usage: tools/tla_money_format.sh    # exit 0 when expected verdicts all match
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="$ROOT/specs/weregild_money_format.tla"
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/weregild-money-format-tla.XXXXXX")"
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

wer21_note() {
  awk '/^id = "WER-21"/{f=1} f && /^\[\[inv\]\]/{f=0} f' "$ROOT/inv.toml"
}

require_artifacts() {
  [[ -s "$ROOT/docs/TLA_MONEY_FORMAT.md" ]] \
    || fail "docs/TLA_MONEY_FORMAT.md is missing or empty"
  grep -q "specs/weregild_money_format.tla" "$ROOT/docs/TLA_MONEY_FORMAT.md" \
    || fail "docs/TLA_MONEY_FORMAT.md does not describe specs/weregild_money_format.tla"
  [[ -s "$ROOT/proof/tla_money_format.json" ]] \
    || fail "proof/tla_money_format.json is missing or empty"
  grep -q '"gate": "TLA-MONEY-FORMAT"' "$ROOT/proof/tla_money_format.json" \
    || fail "proof/tla_money_format.json does not name the TLA-MONEY-FORMAT gate"
  wer21_note | grep -q "specs/weregild_money_format.tla" \
    || fail "inv.toml WER-21 mechanism note does not cite specs/weregild_money_format.tla"
  wer21_note | grep -q "tools/tla_money_format.sh" \
    || fail "inv.toml WER-21 mechanism note does not cite tools/tla_money_format.sh"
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
CONFIGS=("$CFG_DIR"/weregild_money_format*.cfg)
if [[ "${#CONFIGS[@]}" -lt 7 ]]; then
  fail "expected at least 7 money-format configs, found ${#CONFIGS[@]} (zero work is a failure)"
fi

require_invariant "weregild_money_format.cfg"
run_tlc "weregild_money_format.cfg" main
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

check_mutant "weregild_money_format-mutant-wrong-digits.cfg" mutant_wrong_digits "mutant-wrong-digits"
check_mutant "weregild_money_format-mutant-bad-grouping.cfg" mutant_bad_grouping "mutant-bad-grouping"
check_mutant "weregild_money_format-mutant-no-fallback.cfg" mutant_no_fallback "mutant-no-fallback"
check_mutant "weregild_money_format-mutant-rounding-format.cfg" mutant_rounding_format "mutant-rounding-format"
check_mutant "weregild_money_format-mutant-wrong-currency-symbol.cfg" mutant_wrong_currency_symbol "mutant-wrong-currency-symbol"
check_mutant "weregild_money_format-mutant-oracle-non-identity.cfg" mutant_oracle_non_identity "mutant-oracle-non-identity"

echo "tla gate: OK (7 configs, model $MODEL)"
