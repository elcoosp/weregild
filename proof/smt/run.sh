#!/bin/sh
# Run z3 on every proof/smt/*.smt2 file. Every (check-sat) must answer unsat.
# Any sat, unknown, error, or missing answer exits non-zero.
set -eu
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
z3="${Z3:-/opt/homebrew/bin/z3}"
if [ ! -x "$z3" ]; then
  z3=$(command -v z3 || true)
fi
if [ -z "$z3" ] || [ ! -x "$z3" ]; then
  echo "error: z3 not found (set Z3=/path/to/z3)" >&2
  exit 2
fi
tmp=$(mktemp "${TMPDIR:-/tmp}/weregild-smt.XXXXXX")
trap 'rm -f "$tmp"' EXIT HUP INT TERM
echo "solver: $("$z3" --version)"
files=0
checks=0
failed=0
for f in "$here"/*.smt2; do
  [ -f "$f" ] || continue
  base=$(basename "$f")
  expected=0
  while IFS= read -r line; do
    if [ "$line" = "(check-sat)" ]; then
      expected=$((expected + 1))
    fi
  done < "$f"
  if ! "$z3" -T:"${Z3_TIMEOUT:-1500}" "$f" > "$tmp"; then
    echo "FAIL $base: z3 exited non-zero"
    failed=$((failed + 1))
    continue
  fi
  got=0
  bad=0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    got=$((got + 1))
    if [ "$line" != "unsat" ]; then
      echo "FAIL $base: got '$line' (expected unsat)"
      bad=$((bad + 1))
    fi
  done < "$tmp"
  if [ "$got" -ne "$expected" ]; then
    echo "FAIL $base: $got answers for $expected check-sat commands"
    bad=$((bad + 1))
  fi
  files=$((files + 1))
  checks=$((checks + expected))
  if [ "$bad" -ne 0 ]; then
    failed=$((failed + 1))
  else
    echo "unsat $base ($expected checks)"
  fi
done
echo "files=$files checks=$checks failed=$failed"
if [ "$failed" -ne 0 ]; then
  exit 1
fi
