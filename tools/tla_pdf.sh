#!/usr/bin/env bash
# tools/tla_pdf.sh — TLC gate for specs/weregild_pdf.tla.
#
# Runs fifteen configs with the pinned sTLA+ TLC (no JVM):
#   main                             WER-16 PDF well-formedness: header
#                                    %PDF-1.7, trailing %%EOF, byte-accurate
#                                    xref offsets and pointers, page count,
#                                    /Kids, /Contents refs, /Length, exact
#                                    subtotal/tax/total lines, deterministic
#                                    renders and an independent validator
#                                    oracle: no error;
#   mutant-wrong-header              header is %PDF-1.6: must fail;
#   mutant-missing-eof               trailing %%EOF is missing: must fail;
#   mutant-wrong-xref-offset         xref entries are one byte high: must fail;
#   mutant-missing-totals            the totals block is omitted: must fail;
#   mutant-nondeterministic-timestamp /CreationDate differs between renders: must fail;
#   mutant-oracle-xref               oracle xref offsets are off by one: must fail;
#   mutant-oracle-header             oracle expects %PDF-1.6: must fail;
#   mutant-oracle-footer             oracle expects a different last line: must fail;
#   mutant-oracle-pages              oracle expects /Count = pages + 1: must fail;
#   mutant-oracle-totals             oracle expects different amounts: must fail;
#   mutant-page-count-off            emitted /Count is pages + 1: must fail;
#   mutant-drop-kid                  emitted /Kids drops the first page: must fail;
#   mutant-wrong-contents-ref        a Page /Contents points to the wrong object: must fail;
#   mutant-wrong-content-length      a Contents /Length is one byte high: must fail.
#
# TLC binary: $TLC_SH, the vendored tools/tla/tlc.sh first, then tlc.sh on PATH,
#   or ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+ v1.14.0).
# TLC exits 12 on an invariant violation. The gate fails on zero work, requires
# INVARIANT Inv in every config, docs/TLA_PDF.md, proof/tla_pdf.json, and the
# inv.toml WER-16 mechanism note citing the model and this gate. It also
# self-tests the zero-work and missing-INVARIANT guards.
#
# Usage: tools/tla_pdf.sh    # exit 0 when expected verdicts all match
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="$ROOT/specs/weregild_pdf.tla"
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/weregild-pdf-tla.XXXXXX")"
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

wer16_note() {
  awk '/^id = "WER-16"/{f=1} f && /^\[\[inv\]\]/{f=0} f' "$ROOT/inv.toml"
}

require_artifacts() {
  [[ -s "$ROOT/docs/TLA_PDF.md" ]] \
    || fail "docs/TLA_PDF.md is missing or empty"
  grep -q "specs/weregild_pdf.tla" "$ROOT/docs/TLA_PDF.md" \
    || fail "docs/TLA_PDF.md does not describe specs/weregild_pdf.tla"
  [[ -s "$ROOT/proof/tla_pdf.json" ]] \
    || fail "proof/tla_pdf.json is missing or empty"
  grep -q '"gate": "TLA-PDF"' "$ROOT/proof/tla_pdf.json" \
    || fail "proof/tla_pdf.json does not name the TLA-PDF gate"
  wer16_note | grep -q "specs/weregild_pdf.tla" \
    || fail "inv.toml WER-16 mechanism note does not cite specs/weregild_pdf.tla"
  wer16_note | grep -q "tools/tla_pdf.sh" \
    || fail "inv.toml WER-16 mechanism note does not cite tools/tla_pdf.sh"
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
CONFIGS=("$CFG_DIR"/weregild_pdf*.cfg)
if [[ "${#CONFIGS[@]}" -lt 15 ]]; then
  fail "expected at least 15 PDF configs, found ${#CONFIGS[@]} (zero work is a failure)"
fi

require_invariant "weregild_pdf.cfg"
run_tlc "weregild_pdf.cfg" main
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

check_mutant "weregild_pdf-mutant-wrong-header.cfg" mutant_wrong_header "mutant-wrong-header"
check_mutant "weregild_pdf-mutant-missing-eof.cfg" mutant_missing_eof "mutant-missing-eof"
check_mutant "weregild_pdf-mutant-wrong-xref-offset.cfg" mutant_wrong_xref_offset "mutant-wrong-xref-offset"
check_mutant "weregild_pdf-mutant-missing-totals.cfg" mutant_missing_totals "mutant-missing-totals"
check_mutant "weregild_pdf-mutant-nondeterministic-timestamp.cfg" mutant_nondeterministic_timestamp "mutant-nondeterministic-timestamp"
check_mutant "weregild_pdf-mutant-oracle-xref.cfg" mutant_oracle_xref "mutant-oracle-xref"
check_mutant "weregild_pdf-mutant-oracle-header.cfg" mutant_oracle_header "mutant-oracle-header"
check_mutant "weregild_pdf-mutant-oracle-footer.cfg" mutant_oracle_footer "mutant-oracle-footer"
check_mutant "weregild_pdf-mutant-oracle-pages.cfg" mutant_oracle_pages "mutant-oracle-pages"
check_mutant "weregild_pdf-mutant-oracle-totals.cfg" mutant_oracle_totals "mutant-oracle-totals"
check_mutant "weregild_pdf-mutant-page-count-off.cfg" mutant_page_count_off "mutant-page-count-off"
check_mutant "weregild_pdf-mutant-drop-kid.cfg" mutant_drop_kid "mutant-drop-kid"
check_mutant "weregild_pdf-mutant-wrong-contents-ref.cfg" mutant_wrong_contents_ref "mutant-wrong-contents-ref"
check_mutant "weregild_pdf-mutant-wrong-content-length.cfg" mutant_wrong_content_length "mutant-wrong-content-length"

echo "tla gate: OK (15 configs, model $MODEL)"
