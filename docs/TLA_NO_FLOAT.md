# TLA+ model — no-float scanner

`WER-10` covers the G0 no-float gate in `weregild.gates/main.blood`: the
token-level scanner must count every occurrence of `f32`, `f64`, `to_f32`,
`to_f64`, `from_f32` and `from_f64` in library source, skip `//` comments,
double-quoted strings (honouring the backslash escape) and `r#"..."#` raw
strings, and never accept near-miss identifiers (`f64x`, `xf64`, `f64_extra`,
`my_to_f64`, `F64`, `To_f64`, `to_f64x`, ...). A backslash outside a string is
an ordinary byte, not an escape: the byte after it is still scanned. This model
gives the byte scanner an explicit finite-state check against an independent
fixture oracle.

`specs/weregild_no_float.tla` models `weregild.gates/main.blood`:

- `Scan(src)` mirrors `scan`: walks the byte sequence left to right;
  `//` runs to the newline (or EOF); a double quote skips the byte after a
  backslash and closes at the next quote (newlines included); `r#"` runs to the
  first quote-hash pair (or EOF); an identifier is the maximal `[A-Za-z0-9_]`
  run from an ASCII letter or underscore and is reported iff the whole token
  equals one of the six forbidden tokens. Every occurrence is reported in
  source order with duplicates preserved; a backslash is only an escape inside
  a double-quoted string, so `\f64` in code still reports `f64`.
- symbolic characters name the lexical bytes (`QT`, `BS`, `SL`, `NL`, `CR`,
  `HS`, `SP`, letters, digits, `=` `.` `(` `)` `_`).

The finite abstraction is a table of 38 source fixtures: empty and clean code,
bare and all six forbidden tokens, duplicate occurrences, prefix/suffix/
embedded/underscore/mixed-case/digit near-miss identifiers, digit-adjacent
tokens (`1f64`), punctuation boundaries, `//` comments (with and without a
newline, three slashes, a quote inside, CR not ending the comment), a single
slash not being a comment, strings (basic, sentence, escaped quote, escaped
backslash, multiline, unterminated), a backslash outside a string before a
forbidden token (`\f64`), raw strings (basic, inner quote, inner quote then
code, unterminated, `r#` not followed by a quote) and combined comment/string/
code sources.

The independent oracle is table-driven and structurally separate: the
`ORACLE-BEGIN`/`ORACLE-END` block owns `OracleHits` (label to hand-written
expected hit sequence, computed without running the byte scanner), its own
`OracleExactLabel` token table, its own `OracleIdentHit` membership test and
`OracleCandidates` set (independent of `MatchLabel`), and `OracleExpected` for
the oracle-perturbation mutant. It calls no scanner symbol, token constant,
fixture table or scanner mutant flag. `MutWrongOracle` appends a bogus `f64`
expectation to the clean fixture, proving `OracleAgreement` is not an identity
copy.

| File | Role |
| --- | --- |
| `specs/weregild_no_float.tla` | model: byte scanner, identifier matcher, fixture table, independent oracle, the WER-10 invariants |
| `specs/weregild_no_float.cfg` | main config: all 38 fixtures, exact token decision, oracle agreement |
| `specs/weregild_no_float-mutant-no-comment-skip.cfg` | mutant: `//` comments not skipped — must fail |
| `specs/weregild_no_float-mutant-no-string-skip.cfg` | mutant: double-quoted strings not skipped — must fail |
| `specs/weregild_no_float-mutant-no-escape-skip.cfg` | mutant: backslash does not escape a string byte — must fail |
| `specs/weregild_no_float-mutant-no-raw-string-skip.cfg` | mutant: raw strings not skipped — must fail |
| `specs/weregild_no_float-mutant-accept-near-miss.cfg` | mutant: containment replaces exact token equality — must fail |
| `specs/weregild_no_float-mutant-case-insensitive.cfg` | mutant: tokens matched case-insensitively — must fail |
| `specs/weregild_no_float-mutant-comment-across-newline.cfg` | mutant: a line comment runs past the newline — must fail |
| `specs/weregild_no_float-mutant-single-slash-comment.cfg` | mutant: a single slash starts a comment — must fail |
| `specs/weregild_no_float-mutant-backslash-escape.cfg` | mutant: a backslash escapes the next byte everywhere, outside strings too, hiding `\f64` — must fail only via ordered oracle agreement |
| `specs/weregild_no_float-mutant-oracle-non-identity.cfg` | mutant: the independent oracle gains a bogus hit — must fail |
| `tools/tla_no_float.sh` | gate: runs all eleven configs, checks expected verdicts, docs, proof JSON, the WER-10 mechanism note, oracle structural independence and oracle load-bearing self-tests |
| `proof/tla_no_float.json` | gate record |

## Run

```sh
./tools/tla_no_float.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work, requires `INVARIANT Inv` in every config, requires
each mutant to exit 12 with `Error: Invariant Inv is violated`, self-tests the zero-work
and missing-INVARIANT guards, and requires `docs/TLA_NO_FLOAT.md`,
`proof/tla_no_float.json` and the `inv.toml` WER-10 mechanism note citing the model and
the gate.

## Invariants checked (main config)

- `TypeOk`: the cyclic cursor, current fixture and scanned hits stay in sync.
- `OracleAgreement`: the scanner hit sequence equals the independent fixture oracle.
- `CommentSkipped`: comment-only fixtures produce no hit.
- `StringSkipped`: string-only fixtures produce no hit.
- `RawStringSkipped`: raw-string-only fixtures produce no hit.
- `NearMissRejected`: near-miss identifier fixtures produce no hit.
- `CommentTerminatesAtNewline`: code after `//` on the next line is flagged.
- `SlashNotComment`: a single slash does not hide a token.
- `EscapedQuoteStaysInString`: an escaped quote does not end the string.
- `IdentDecisionExact`: over the finite candidate identifier set, a token is
  reported iff it is exactly one of the six forbidden tokens.
- `Inv`: conjunction of the above.

## Mutant sensitivity

Each mutant enables one scanner or oracle defect and is expected to violate `Inv`:

- `MutNoCommentSkip` disables the `//` comment skip;
- `MutNoStringSkip` disables the double-quoted string skip;
- `MutNoEscapeSkip` stops honouring the backslash escape inside strings;
- `MutNoRawStringSkip` disables the `r#"..."#` raw-string skip;
- `MutAcceptNearMiss` matches forbidden tokens as substrings instead of exact
  identifiers;
- `MutCaseInsensitive` folds identifiers to lower case before matching;
- `MutCommentAcrossNewline` lets a line comment run past the newline to EOF;
- `MutSingleSlashComment` treats any single slash as a comment start;
- `MutBackslashEscape` lets a backslash escape the next byte everywhere, not only
  inside a double-quoted string, so a code `\f64` is hidden; every other invariant
  still holds and only ordered `OracleAgreement` catches it on the
  `backslash_before_token` fixture (the previous 37-fixture model passed this
  mutant with no error);
- `MutWrongOracle` adds a bogus hit to the independent oracle.
