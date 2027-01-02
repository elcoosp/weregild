#!/usr/bin/env bash
# tools/tla_no_float.sh — TLC gate for specs/weregild_no_float.tla.
#
# Runs eleven configs with the pinned sTLA+ TLC (no JVM):
#   main                             G0 no-float scanner over 36 source fixtures
#                                    (allowed tokens, duplicates, near misses,
#                                    comments, strings, raw strings) against an
#                                    independent fixture oracle: no error;
#   mutant-no-comment-skip           // comments not skipped: must fail;
#   mutant-no-string-skip            double-quoted strings not skipped: must fail;
#   mutant-no-escape-skip            backslash does not escape a string byte: must fail;
#   mutant-no-raw-string-skip        raw strings not skipped: must fail;
#   mutant-accept-near-miss          containment replaces exact token equality: must fail;
#   mutant-case-insensitive          tokens matched case-insensitively: must fail;
#   mutant-comment-across-newline    a line comment runs past the newline: must fail;
#   mutant-single-slash-comment      a single slash starts a comment: must fail;
#   mutant-backslash-escape          a backslash escapes the next byte everywhere,
#                                    outside strings too (hiding \f64): must fail;
#   mutant-oracle-non-identity       the independent oracle gains a bogus hit: must fail.
#
# TLC binary: $TLC_SH, the vendored tools/tla/tlc.sh first, then tlc.sh on PATH,
#   or ~/.capy/artifacts/captain-bloody/scripts/tlc.sh (pinned sTLA+ v1.14.0).
# TLC exits 12 on an invariant violation. The gate fails on zero work (no configs
# or no generated states), requires INVARIANT Inv in every config, self-tests the
# zero-work and missing-INVARIANT guards, checks that the ORACLE block calls no
# scanner symbol (and that the check rejects a leaking oracle), and self-tests
# that OracleAgreement is load-bearing: the backslash-escape mutant fails with
# the clause and escapes when the clause is removed from Inv. It also requires
# docs/TLA_NO_FLOAT.md, proof/tla_no_float.json and the inv.toml WER-10
# mechanism note citing this model and this gate.
#
# Usage: tools/tla_no_float.sh    # exit 0 when expected verdicts all match
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="$ROOT/specs/weregild_no_float.tla"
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/weregild-no-float-tla.XXXXXX")"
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

ORACLE_FORBIDDEN="Scan ScanFrom SkipComment SkipString SkipStringBody SkipRaw SkipRawBody IdentEnd HitAppend MatchLabel ExactLabel ContainsLabel Contains Fold Lower IsLineCommentAt IsRawAt IsIdentStart IsIdentCont TokF32 TokF64 TokToF32 TokToF64 TokFromF32 TokFromF64 Fixtures MutNoCommentSkip MutNoStringSkip MutNoEscapeSkip MutNoRawStringSkip MutAcceptNearMiss MutCaseInsensitive MutCommentAcrossNewline MutSingleSlashComment MutBackslashEscape"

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
  for sym in OracleHits OracleExpected OracleIdentHit OracleCandidates; do
    printf '%s\n' "$body" | grep -q "$sym" \
      || fail "$label oracle lacks its own $sym"
  done
}

selftest_oracle() {
  check_oracle_independence "$MODEL" model
  {
    echo '(* ORACLE-BEGIN *)'
    echo 'Leak == Scan(<<"f","6","4">>)'
    echo '(* ORACLE-END *)'
  } > "$WORK/oracle-leak.tla"
  if ( check_oracle_independence "$WORK/oracle-leak.tla" leak ) >/dev/null 2>&1; then
    fail "oracle-independence guard did not fail on an oracle that calls the scanner"
  fi

  # A scanner mutation only the ordered oracle agreement catches.
  run_tlc "weregild_no_float-mutant-backslash-escape.cfg" selftest_oracle_only
  nonzero_work "$WORK/selftest_oracle_only.log" selftest_oracle_only >/dev/null
  if [[ "$TLC_RC" -ne 12 ]] \
    || ! grep -q "Error: Invariant Inv is violated" "$WORK/selftest_oracle_only.log"; then
    fail "oracle-only backslash-escape mutant did not fail (oracle clause not load-bearing)" \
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
    "weregild_no_float-mutant-backslash-escape.cfg" selftest_oracle_less
  nonzero_work "$WORK/selftest_oracle_less.log" selftest_oracle_less >/dev/null
  if [[ "$TLC_RC" -ne 0 ]] \
    || ! grep -q "No error has been found" "$WORK/selftest_oracle_less.log"; then
    fail "removing the OracleAgreement clause did not lose sensitivity" \
      "$WORK/selftest_oracle_less.log"
  fi
  echo "tla gate: self-test oracle independence and load-bearing PASS"
}

wer10_note() {
  awk '/^id = "WER-10"/{f=1} f && /^\[\[inv\]\]/{f=0} f' "$ROOT/inv.toml"
}

require_artifacts() {
  [[ -s "$ROOT/docs/TLA_NO_FLOAT.md" ]] \
    || fail "docs/TLA_NO_FLOAT.md is missing or empty"
  grep -q "specs/weregild_no_float.tla" "$ROOT/docs/TLA_NO_FLOAT.md" \
    || fail "docs/TLA_NO_FLOAT.md does not describe specs/weregild_no_float.tla"
  [[ -s "$ROOT/proof/tla_no_float.json" ]] \
    || fail "proof/tla_no_float.json is missing or empty"
  grep -q '"gate": "TLA-NO-FLOAT"' "$ROOT/proof/tla_no_float.json" \
    || fail "proof/tla_no_float.json does not name the TLA-NO-FLOAT gate"
  wer10_note | grep -q "specs/weregild_no_float.tla" \
    || fail "inv.toml WER-10 mechanism note does not cite specs/weregild_no_float.tla"
  wer10_note | grep -q "tools/tla_no_float.sh" \
    || fail "inv.toml WER-10 mechanism note does not cite tools/tla_no_float.sh"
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
CONFIGS=("$CFG_DIR"/weregild_no_float*.cfg)
if [[ "${#CONFIGS[@]}" -lt 11 ]]; then
  fail "expected at least 11 no-float scanner configs, found ${#CONFIGS[@]} (zero work is a failure)"
fi

require_invariant "weregild_no_float.cfg"
selftest_oracle
run_tlc "weregild_no_float.cfg" main
main_counts="$(nonzero_work "$WORK/main.log" main)"
[[ "$TLC_RC" -eq 0 ]] \
  || fail "main config exited $TLC_RC (expected 0)" "$WORK/main.log"
grep -q "No error has been found" "$WORK/main.log" \
  || fail "main config found an error (expected no error)" "$WORK/main.log"
echo "tla gate: main                                PASS (states generated/distinct: $main_counts)"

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

check_mutant "weregild_no_float-mutant-no-comment-skip.cfg" mutant_no_comment_skip "mutant-no-comment-skip"
check_mutant "weregild_no_float-mutant-no-string-skip.cfg" mutant_no_string_skip "mutant-no-string-skip"
check_mutant "weregild_no_float-mutant-no-escape-skip.cfg" mutant_no_escape_skip "mutant-no-escape-skip"
check_mutant "weregild_no_float-mutant-no-raw-string-skip.cfg" mutant_no_raw_string_skip "mutant-no-raw-string-skip"
check_mutant "weregild_no_float-mutant-accept-near-miss.cfg" mutant_accept_near_miss "mutant-accept-near-miss"
check_mutant "weregild_no_float-mutant-case-insensitive.cfg" mutant_case_insensitive "mutant-case-insensitive"
check_mutant "weregild_no_float-mutant-comment-across-newline.cfg" mutant_comment_across_newline "mutant-comment-across-newline"
check_mutant "weregild_no_float-mutant-single-slash-comment.cfg" mutant_single_slash_comment "mutant-single-slash-comment"
check_mutant "weregild_no_float-mutant-backslash-escape.cfg" mutant_backslash_escape "mutant-backslash-escape"
check_mutant "weregild_no_float-mutant-oracle-non-identity.cfg" mutant_oracle_non_identity "mutant-oracle-non-identity"

# The other files must exist as well, not silently drop out of the gate.
for cfg in \
  weregild_no_float.cfg \
  weregild_no_float-mutant-no-comment-skip.cfg \
  weregild_no_float-mutant-no-string-skip.cfg \
  weregild_no_float-mutant-no-escape-skip.cfg \
  weregild_no_float-mutant-no-raw-string-skip.cfg \
  weregild_no_float-mutant-accept-near-miss.cfg \
  weregild_no_float-mutant-case-insensitive.cfg \
  weregild_no_float-mutant-comment-across-newline.cfg \
  weregild_no_float-mutant-single-slash-comment.cfg \
  weregild_no_float-mutant-backslash-escape.cfg \
  weregild_no_float-mutant-oracle-non-identity.cfg; do
  [[ -f "$CFG_DIR/$cfg" ]] || fail "expected config $cfg is missing (zero work is a failure)"
  require_invariant "$cfg"
done

echo "tla gate: OK (11 configs, model $MODEL)"
