#!/usr/bin/env bash
# tools/tla_einvoice.sh — TLC gate for specs/weregild_einvoice.tla.
#
# Runs fifteen configs with the pinned sTLA+ TLC (no JVM):
#   main                              WER-31 UBL 2.1 / EN 16931 e-invoice:
#                                     deterministic XML, tax total and legal
#                                     monetary totals equal the invoice
#                                     arithmetic, per-line nets, XML-escaped
#                                     text, typed refusals and an independent
#                                     validator oracle: no error;
#   mutant-unescaped-ampersand        '&' is emitted raw: must fail;
#   mutant-totals-mismatch            TaxAmount is one minor unit too high: must fail;
#   mutant-missing-line-net           per-line LineExtensionAmount omitted: must fail;
#   mutant-wrong-total                PayableAmount is one minor unit too high: must fail;
#   mutant-empty-number-accepted      a blank invoice number is accepted: must fail;
#   mutant-nondeterministic-output    the document carries the render call index: must fail;
#   mutant-oracle-non-identity        the oracle expects TaxAmount one minor unit high: must fail;
#   mutant-wrong-escape-map           implementation escapes '<' as &LT;: must fail;
#   mutant-wrong-price-format         implementation formats amounts with a comma: must fail;
#   mutant-wrong-quantity-format      implementation prints raw quantity tenths: must fail;
#   mutant-wrong-rounding             implementation truncates instead of half-even: must fail;
#   mutant-wrong-blank                implementation treats only '' as blank: must fail;
#   mutant-wrong-leap                 implementation never accepts a leap day: must fail;
#   mutant-wrong-attr                 implementation spells currencyId lower-case: must fail.
#
# TLC binary: $TLC_SH, the vendored tools/tla/tlc.sh first, then tlc.sh on PATH,
#   or ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+ v1.14.0).
# TLC exits 12 on an invariant violation. The gate fails on zero work, requires
# INVARIANT Inv in every config, docs/TLA_EINVOICE.md, proof/tla_einvoice.json,
# and the inv.toml WER-31 mechanism note citing the model and this gate. It also
# self-tests the zero-work and missing-INVARIANT guards.
#
# Usage: tools/tla_einvoice.sh    # exit 0 when expected verdicts all match
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="$ROOT/specs/weregild_einvoice.tla"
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/weregild-einvoice-tla.XXXXXX")"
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

wer31_note() {
  awk '/^id = "WER-31"/{f=1} f && /^\[\[inv\]\]/{f=0} f' "$ROOT/inv.toml"
}

require_artifacts() {
  [[ -s "$ROOT/docs/TLA_EINVOICE.md" ]] \
    || fail "docs/TLA_EINVOICE.md is missing or empty"
  grep -q "specs/weregild_einvoice.tla" "$ROOT/docs/TLA_EINVOICE.md" \
    || fail "docs/TLA_EINVOICE.md does not describe specs/weregild_einvoice.tla"
  [[ -s "$ROOT/proof/tla_einvoice.json" ]] \
    || fail "proof/tla_einvoice.json is missing or empty"
  grep -q '"gate": "TLA-EINVOICE"' "$ROOT/proof/tla_einvoice.json" \
    || fail "proof/tla_einvoice.json does not name the TLA-EINVOICE gate"
  wer31_note | grep -q "specs/weregild_einvoice.tla" \
    || fail "inv.toml WER-31 mechanism note does not cite specs/weregild_einvoice.tla"
  wer31_note | grep -q "tools/tla_einvoice.sh" \
    || fail "inv.toml WER-31 mechanism note does not cite tools/tla_einvoice.sh"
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
CONFIGS=("$CFG_DIR"/weregild_einvoice*.cfg)
if [[ "${#CONFIGS[@]}" -lt 15 ]]; then
  fail "expected at least 15 e-invoice configs, found ${#CONFIGS[@]} (zero work is a failure)"
fi

require_invariant "weregild_einvoice.cfg"
run_tlc "weregild_einvoice.cfg" main
main_counts="$(nonzero_work "$WORK/main.log" main)"
[[ "$TLC_RC" -eq 0 ]] \
  || fail "main config exited $TLC_RC (expected 0)" "$WORK/main.log"
grep -q "No error has been found" "$WORK/main.log" \
  || fail "main config found an error (expected no error)" "$WORK/main.log"
echo "tla gate: main                                   PASS (states generated/distinct: $main_counts)"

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

check_mutant "weregild_einvoice-mutant-unescaped-ampersand.cfg" mutant_unescaped_ampersand "mutant-unescaped-ampersand"
check_mutant "weregild_einvoice-mutant-totals-mismatch.cfg" mutant_totals_mismatch "mutant-totals-mismatch"
check_mutant "weregild_einvoice-mutant-missing-line-net.cfg" mutant_missing_line_net "mutant-missing-line-net"
check_mutant "weregild_einvoice-mutant-wrong-total.cfg" mutant_wrong_total "mutant-wrong-total"
check_mutant "weregild_einvoice-mutant-empty-number-accepted.cfg" mutant_empty_number_accepted "mutant-empty-number-accepted"
check_mutant "weregild_einvoice-mutant-nondeterministic-output.cfg" mutant_nondeterministic_output "mutant-nondeterministic-output"
check_mutant "weregild_einvoice-mutant-oracle-non-identity.cfg" mutant_oracle_non_identity "mutant-oracle-non-identity"
check_mutant "weregild_einvoice-mutant-wrong-escape-map.cfg" mutant_wrong_escape_map "mutant-wrong-escape-map"
check_mutant "weregild_einvoice-mutant-wrong-price-format.cfg" mutant_wrong_price_format "mutant-wrong-price-format"
check_mutant "weregild_einvoice-mutant-wrong-quantity-format.cfg" mutant_wrong_quantity_format "mutant-wrong-quantity-format"
check_mutant "weregild_einvoice-mutant-wrong-rounding.cfg" mutant_wrong_rounding "mutant-wrong-rounding"
check_mutant "weregild_einvoice-mutant-wrong-blank.cfg" mutant_wrong_blank "mutant-wrong-blank"
check_mutant "weregild_einvoice-mutant-wrong-leap.cfg" mutant_wrong_leap "mutant-wrong-leap"
check_mutant "weregild_einvoice-mutant-wrong-attr.cfg" mutant_wrong_attr "mutant-wrong-attr"

echo "tla gate: OK (15 configs, model $MODEL)"
