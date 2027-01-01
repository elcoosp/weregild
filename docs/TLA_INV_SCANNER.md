# TLA+ model — INV-id scanner

`WER-25` covers the INV-id gate in `weregild.gates/invmap.blood`: the scanner
must count the INV ids in a test title, in the contiguous standalone comment
block directly above the test, and in the first contiguous standalone comment
block inside the test body, deduplicating ids in first-seen order, and it must
never accept a near-miss token (`WER-`, `WER-06x`, `WEB-06`, `WER-06_`,
`_WER-06`, `wer-06`, `WER--06`, `WER.06`). This model gives `tokenize`,
`collect_inv_ids` and `scan_tests` an explicit finite state-machine check
against an independent ordered line-level oracle.

`specs/weregild_inv_scanner.tla` models `weregild.gates/invmap.blood`:

- `CollectIds(text)` mirrors `collect_inv_ids`: it walks the characters of a
  title or comment, finds an identifier token exactly `WER` followed by `-`,
  at least one digit and a non-ident-cont character (or end of text), and
  appends the matched `WER-<digits>` once in first-seen order;
- `TokensOf(src)` mirrors `tokenize` over abstract source lines: blank lines
  occupy a line number, a comment line is a standalone `//` comment, an inline
  line is code followed by a non-standalone comment, a code line is an
  identifier, a test line emits `test "<title>" {` tokens on one line, and a
  test-tail line appends a non-standalone trailing comment on that same line
  (it follows the `{`, so the body scan stops there);
- `ScanTests(toks)` mirrors `scan_tests`: a `test` identifier followed by a
  string is a test; its ids come from the title, then from the contiguous
  standalone comment tokens whose line is `want_line - 1` walking upward, then
  from the first contiguous standalone comment block after the first `{`
  (the first comment is accepted regardless of a line gap, subsequent ones
  require `line = last_line + 1`);
- the ids are held as a sequence appended only when absent, so duplicates
  collapse in first-seen order.

The finite abstraction has a table of candidate texts (valid single, multi and
duplicate ids, punctuation boundaries, mixed near-miss plus valid, plain
comments, a comment-only decoy and nine near-miss classes) and a table of 47
abstract source fixtures built from six line templates. The fixtures reach
the boundaries: blank line breaking the preceding comment block, inline
comments not counted, nearby blank lines inside the body, a second body block
ignored, a body comment after a code line, a trailing inline comment on the
test line, an id repeated across the title, preceding and body fields or
across two comment lines, two tests sharing a preceding comment, a
comment-only decoy, an empty body, and the first-seen field and line order
across title, preceding and two body comment lines.

The independent oracle is table-driven, ordered and line-level: the
`ORACLE-BEGIN`/`ORACLE-END` block owns `OracleTextIdsSeq` (a label to ordered
expected id sequence table) and its own dedup helpers, and calls no scanner
symbol (`CollectIds`, the tokenizer, `ScanTests`, the `TextChars` fixture table
or any scanner mutant flag). `OracleScan` decides test lines, preceding comment
runs and the first body comment run from line kinds and adjacency instead of
the token stream and line-number walk, and returns the exact first-seen id
sequence: title ids, nearest preceding comment line first, then the body block
top-down. `OracleAgreement` compares that ordered sequence, not just the set.
`MutWrongOracle` adds a bogus id to the oracle, proving `OracleAgreement` is
not an identity copy; `MutFieldOrder` flips the scanner's field precedence
(body, preceding, title) so the id set still matches but the order does not,
and only the ordered oracle agreement catches it.

| File | Role |
| --- | --- |
| `specs/weregild_inv_scanner.tla` | model: char-level id scanner, tokenizer, `scan_tests`, line-level oracle, the WER-25 invariants |
| `specs/weregild_inv_scanner.cfg` | main config: titles, preceding comments, body comments, dedup, near-miss rejection and oracle agreement |
| `specs/weregild_inv_scanner-mutant-accept-near-miss.cfg` | mutant: near-miss text accepted as an id — must fail |
| `specs/weregild_inv_scanner-mutant-ignore-title.cfg` | mutant: title ids not collected — must fail |
| `specs/weregild_inv_scanner-mutant-preceding-across-blank.cfg` | mutant: preceding block crosses a blank line — must fail |
| `specs/weregild_inv_scanner-mutant-inline-preceding.cfg` | mutant: non-standalone comment counted as preceding — must fail |
| `specs/weregild_inv_scanner-mutant-body-later-blocks.cfg` | mutant: every standalone body comment collected — must fail |
| `specs/weregild_inv_scanner-mutant-ignore-body.cfg` | mutant: body ids not collected — must fail |
| `specs/weregild_inv_scanner-mutant-no-dedup.cfg` | mutant: cross-field dedup dropped, so a repeated id appears twice — must fail |
| `specs/weregild_inv_scanner-mutant-body-inline.cfg` | mutant: body block ignores the standalone flag and takes a trailing comment on the test line — must fail |
| `specs/weregild_inv_scanner-mutant-field-order.cfg` | mutant: scanner collects body, preceding then title, flipping first-seen order while the id set matches — must fail only via ordered oracle agreement |
| `specs/weregild_inv_scanner-mutant-oracle-non-identity.cfg` | mutant: the independent oracle gains a bogus id — must fail |
| `tools/tla_inv_scanner.sh` | gate: runs all eleven configs, checks expected verdicts, docs, proof JSON, the WER-25 mechanism note, oracle structural independence and oracle load-bearing self-tests |
| `proof/tla_inv_scanner.json` | gate record |

## Run

```sh
./tools/tla_inv_scanner.sh
```

The gate uses the vendored pinned sTLA+ runner at `tools/tla/tlc.sh` (override with
`TLC_SH=...`). It fails on zero work, requires `INVARIANT Inv` in every config, requires
each mutant to exit 12 with `Error: Invariant Inv is violated`, and self-tests the
zero-work and missing-INVARIANT guards. It also checks that the `ORACLE-BEGIN`/`ORACLE-END`
block calls no scanner symbol (and that the check rejects a leaking oracle), and self-tests
that `OracleAgreement` is load-bearing: the field-order mutant fails with the clause and
escapes when the clause is removed from `Inv`. It requires `docs/TLA_INV_SCANNER.md`,
`proof/tla_inv_scanner.json` and the `inv.toml` WER-25 mechanism note citing the model and
the gate.

## Invariants checked (main config)

- `TestDetection`: the number of scanned tests equals the number of test lines; a
  comment or string decoy does not create a test.
- `TitleIdCounted`: every id in a test title's expected set is found.
- `PrecedingCommentIdCounted`: every id in the contiguous standalone comment block
  directly above a test is found.
- `BodyCommentIdCounted`: every id in the first contiguous standalone comment block
  in the test body is found.
- `NearMissRejected`: no near-miss text yields any id token.
- `NoDuplicateIds`: a test's id list has no duplicates.
- `OracleAgreement`: per-test scanner id sequence equals the independent ordered oracle
  (line and ordered id sequence) on every fixture.
- `TypeOk`: the cyclic cursor, source and derived tokens/scans stay in sync with the
  fixture table.
- `Inv`: conjunction of the above.

## Mutant sensitivity

Each mutant enables one scanner or oracle defect and is expected to violate `Inv`:

- `MutAcceptNearMiss` drops the digit and trailing ident-cont guards, so `WER-06x`
  and `WER-` style near misses are accepted;
- `MutIgnoreTitle` skips the title id collection;
- `MutPrecedingAcrossBlank` drops the preceding line-contiguity check and walks past
  a blank line;
- `MutInlinePreceding` ignores the standalone flag when walking preceding comments;
- `MutBodyLaterBlocks` collects every standalone body comment after the brace
  instead of only the first contiguous block;
- `MutIgnoreBody` skips the body id collection;
- `MutNoDedup` drops the cross-field uniqueness check in `AppendAll`, so an id
  repeated between the title, preceding block and body block is listed twice
  and `NoDuplicateIds` fails;
- `MutBodyInline` drops the standalone flag from the body block, so a trailing
  comment on the test line after `{` is counted and `OracleAgreement` fails;
- `MutFieldOrder` collects the body field first, then the preceding block, then the
  title, so the id set is unchanged but the first-seen sequence flips;
  `TitleIdCounted`, `PrecedingCommentIdCounted`, `BodyCommentIdCounted`,
  `NearMissRejected`, `NoDuplicateIds` and `TestDetection` all still hold, so only
  ordered `OracleAgreement` fails (the previous set-based oracle passed this mutant);
- `MutWrongOracle` adds a bogus id to the independent oracle, breaking
  `OracleAgreement`.
