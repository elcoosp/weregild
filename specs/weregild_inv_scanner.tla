--------------------------- MODULE weregild_inv_scanner ---------------------------
(*
  Protocol-level TLA+ model of weregild's INV-id gate (WER-25):
  weregild.gates/invmap.blood's tokenize, collect_inv_ids and scan_tests.

  Modelled from:
    weregild.gates/invmap.blood
      is_ident_start(c): ASCII letter or underscore; is_ident_cont(c): ident
        start or digit;
      collect_inv_ids(text, invs): scans the bytes of a title or comment for
        an identifier token exactly "WER", followed immediately by "-", one or
        more digits and a non-ident-cont character (or end of text), appending
        the matched "WER-<digits>" once (first-seen order);
      tokenize(src): lexes comments ("//" to end of line, standalone when only
        whitespace precedes), strings, identifiers and punctuation, tracking
        each token's line and standalone flag;
      scan_tests(src): for every `test "<title>"` finds the INV-id tokens in
        (a) the title, (b) the contiguous standalone comment block directly
        above the test (line+1 = test line, walking upward), and (c) the first
        contiguous standalone comment block inside the test body after the
        first `{` (the first comment is accepted regardless of a line gap, the
        rest require line = last_line+1). Ids are deduplicated first-seen.

  Finite abstraction:
    candidate title/comment texts are sequences of characters from a table
    covering valid single, multi and duplicate ids, punctuation boundaries,
    a mixed near-miss + valid text, and near misses (bare hyphen, trailing
    letter, underscore, lower case, double hyphen, dot, embedded after
    underscore, empty). An abstract source file is a sequence of lines drawn
    from finite templates (blank, standalone comment, inline comment, code,
    test line with its `{`, test line with a trailing inline comment after
    its `{`). Line index is the physical line number; blank lines still
    occupy a line. Sources enumerate boundary cases: title ids, dedup,
    preceding comment block direct/blank-separated/inline/two-deep,
    body comment block direct/after code/two blocks/after blank/inline,
    a trailing inline comment on the test line, ids repeated across the
    title/preceding/body fields and across comment lines, two tests sharing
    a preceding comment, a comment-only decoy and empty body. Fixtures also
    pin the first-seen precedence across all three fields and across two body
    comment lines.

  Independent oracle:
    OracleTextIdsSeq is a label -> expected-id-sequence table defined
    independently of the character scanner (it never calls CollectIds, the
    tokenizer, TextChars or any other scanner helper). OracleScan works from
    the line structure (line kind and line adjacency) rather than the token
    stream and line-number walk: the expected ids for a test line are its
    title-table ids, the ids of the contiguous standalone comment lines above
    it (nearest first), and the ids of the first contiguous comment block
    after the first non-blank line following the test (none when the test line
    itself carries a trailing comment, since the body scan stops at that
    non-standalone token). OracleAgreement compares the exact ordered id
    sequence, not just the id set, so a field-order or first-seen-order
    defect is caught only by agreement with the oracle. MutWrongOracle
    perturbs the oracle with an extra id, proving agreement is not an
    identity copy.

  Main config checks:
    TypeOk                    : the cyclic cursor, current source and derived
                                tokens/scans stay in sync with the fixtures
    TestDetection             : number of scanned tests equals the number of
                                test lines (comment/string decoys ignored)
    TitleIdCounted            : every title-table id of a test is found
    PrecedingCommentIdCounted : every id of the contiguous standalone comment
                                block immediately above a test is found
    BodyCommentIdCounted      : every id of the first contiguous standalone
                                comment block in the test body is found
    NearMissRejected          : no near-miss text yields any id token
    NoDuplicateIds            : a test's id list has no duplicates
    OracleAgreement           : per-test scanner id sequence equals the
                                independent ordered oracle (line and ordered
                                id sequence) on every fixture
    Inv                       : conjunction of the above

  Mutants flip one scanner/oracle defect at a time and must fail:
    MutAcceptNearMiss        : the trailing ident-cont/digit guards are
                               dropped, so "WER-06x" style near misses are
                               accepted
    MutIgnoreTitle           : the title ids are not collected
    MutPrecedingAcrossBlank  : the preceding block ignores line contiguity and
                               crosses blank lines
    MutInlinePreceding       : the preceding block accepts non-standalone
                               comments
    MutBodyLaterBlocks       : the body scanner accepts every standalone
                               comment after the brace, not just the first
                               contiguous block
    MutIgnoreBody            : the body ids are not collected
    MutNoDedup               : ids collected from a second field (title,
                               preceding block, body block) are appended
                               without the cross-field uniqueness check, so a
                               repeated id shows up twice in one test's list
    MutBodyInline            : the body block drops the standalone flag and
                               accepts a trailing non-standalone comment on
                               the test line itself
    MutFieldOrder            : the scanner collects the body field first, then
                               the preceding block, then the title, so the id
                               set stays right but the first-seen order flips
                               (only ordered OracleAgreement catches it)
    MutWrongOracle           : the independent oracle gains an extra bogus id
*)
EXTENDS Naturals, Sequences, FiniteSets

CONSTANTS
  MutAcceptNearMiss,
  MutIgnoreTitle,
  MutPrecedingAcrossBlank,
  MutInlinePreceding,
  MutBodyLaterBlocks,
  MutIgnoreBody,
  MutNoDedup,
  MutBodyInline,
  MutFieldOrder,
  MutWrongOracle

IdentStartChars ==
  {"A","B","C","D","E","F","G","H","I","J","K","L","M",
   "N","O","P","Q","R","S","T","U","V","W","X","Y","Z",
   "a","b","c","d","e","f","g","h","i","j","k","l","m",
   "n","o","p","q","r","s","t","u","v","w","x","y","z","_"}

DigitChars == {"0","1","2","3","4","5","6","7","8","9"}

IsIdentStart(c) == c \in IdentStartChars

IsIdentCont(c) == IsIdentStart(c) \/ c \in DigitChars

TestKw == <<"t","e","s","t">>

SW == <<"W","E","R","-">>
Id0 == SW \o <<"0">>
Id01 == SW \o <<"0","1">>
Id02 == SW \o <<"0","2">>
Id04 == SW \o <<"0","4">>
Id06 == SW \o <<"0","6">>
Id07 == SW \o <<"0","7">>
Id10 == SW \o <<"1","0">>
Id11 == SW \o <<"1","1">>
Id17 == SW \o <<"1","7">>
Id99 == SW \o <<"9","9">>

TextChars(lbl) ==
  CASE lbl = "valid_one" -> Id06
    [] lbl = "valid_two" -> Id01 \o <<" ">> \o Id11
    [] lbl = "valid_dup" -> Id10 \o <<" ">> \o Id01 \o <<" ">> \o Id10
    [] lbl = "valid_punct" -> <<"(">> \o Id02 \o <<")">>
    [] lbl = "valid_comment" -> <<"I","N","V","-","i","d",":"," ">> \o Id04
    [] lbl = "valid_zero" -> Id0
    [] lbl = "valid_mixed" -> Id06 \o <<"x">> \o <<" ">> \o Id07
    [] lbl = "valid_suffix" -> <<"x"," ">> \o Id17
    [] lbl = "plain" -> <<"n","o"," ","i","d"," ","h","e","r","e">>
    [] lbl = "plain2" -> <<"h","d","r">>
    [] lbl = "decoy" ->
         <<"t","e","s","t"," ","f","a","k","e"," ","W","E","R","-",
           "0","1"," ","{">>
    [] lbl = "nm_bare" -> SW
    [] lbl = "nm_trail" -> Id06 \o <<"x">>
    [] lbl = "nm_prefix" -> <<"W","E","B","-","0","6">>
    [] lbl = "nm_embed" -> <<"_">> \o Id06
    [] lbl = "nm_underscore" -> Id06 \o <<"_">>
    [] lbl = "nm_lower" -> <<"w","e","r","-","0","6">>
    [] lbl = "nm_double" -> SW \o <<"-","0","6">>
    [] lbl = "nm_dot" -> <<"W","E","R",".","0","6">>
    [] lbl = "nm_empty" -> <<>>
    [] OTHER -> <<>>

NearMissLabels ==
  << "nm_bare", "nm_trail", "nm_prefix", "nm_embed", "nm_underscore",
     "nm_lower", "nm_double", "nm_dot", "nm_empty" >>

(* ---------------- implementation: collect_inv_ids (char scanner) ---------------- *)

RECURSIVE IdentRunEnd(_, _)
IdentRunEnd(text, p) ==
  IF p <= Len(text) /\ IsIdentCont(text[p])
  THEN IdentRunEnd(text, p + 1)
  ELSE p

RECURSIVE DigitRunEnd(_, _)
DigitRunEnd(text, p) ==
  IF p <= Len(text) /\ text[p] \in DigitChars
  THEN DigitRunEnd(text, p + 1)
  ELSE p

RECURSIVE SeqContains(_, _, _)
SeqContains(seq, id, i) ==
  IF i > Len(seq) THEN FALSE
  ELSE IF seq[i] = id THEN TRUE
  ELSE SeqContains(seq, id, i + 1)

AppendUnique(seq, id) ==
  IF SeqContains(seq, id, 1) THEN seq ELSE Append(seq, id)

AcceptInvToken(text, ds, j) ==
  IF MutAcceptNearMiss
  THEN TRUE
  ELSE j > ds /\ (j > Len(text) \/ ~IsIdentCont(text[j]))

RECURSIVE CollectFrom(_, _, _)
CollectFrom(text, p, acc) ==
  IF p > Len(text) THEN acc
  ELSE IF IsIdentStart(text[p]) THEN
    LET q == IdentRunEnd(text, p)
    IN IF (q - p = 3 /\ text[p] = "W" /\ text[p+1] = "E" /\ text[p+2] = "R"
           /\ q <= Len(text) /\ text[q] = "-")
       THEN LET ds == q + 1
                j == DigitRunEnd(text, ds)
            IN IF AcceptInvToken(text, ds, j)
               THEN CollectFrom(text, j, AppendUnique(acc, SubSeq(text, p, j - 1)))
               ELSE CollectFrom(text, j, acc)
       ELSE CollectFrom(text, q, acc)
  ELSE CollectFrom(text, p + 1, acc)

CollectIds(text) == CollectFrom(text, 1, <<>>)

(* ---------------- implementation: tokenize and scan_tests ---------------- *)

Blank == [kind |-> "blank"]
CodeLine == [kind |-> "code"]
CommentLine(lbl) == [kind |-> "comment", label |-> lbl]
InlineLine(lbl) == [kind |-> "inline", label |-> lbl]
TestLine(lbl) == [kind |-> "test", label |-> lbl]
TestTailLine(lbl, clbl) == [kind |-> "test", label |-> lbl, tail |-> clbl]

TokensOfLine(l, ln) ==
  CASE l.kind = "blank" -> <<>>
    [] l.kind = "comment" ->
         << [kind |-> "comment", text |-> TextChars(l.label),
             line |-> ln, standalone |-> TRUE] >>
    [] l.kind = "inline" ->
         << [kind |-> "ident", text |-> <<"l","e","t">>,
             line |-> ln, standalone |-> FALSE],
            [kind |-> "comment", text |-> TextChars(l.label),
             line |-> ln, standalone |-> FALSE] >>
    [] l.kind = "code" ->
         << [kind |-> "ident", text |-> <<"l","e","t">>,
             line |-> ln, standalone |-> FALSE] >>
    [] l.kind = "test" ->
         LET base ==
               << [kind |-> "ident", text |-> TestKw,
                   line |-> ln, standalone |-> FALSE],
                  [kind |-> "str", text |-> TextChars(l.label),
                   line |-> ln, standalone |-> FALSE],
                  [kind |-> "punct", text |-> <<"{">>,
                   line |-> ln, standalone |-> FALSE] >>
         IN IF "tail" \in DOMAIN l
            THEN Append(base,
                        [kind |-> "comment", text |-> TextChars(l.tail),
                         line |-> ln, standalone |-> FALSE])
            ELSE base
    [] OTHER -> <<>>

RECURSIVE TokensFrom(_, _, _)
TokensFrom(src, ln, acc) ==
  IF ln > Len(src) THEN acc
  ELSE TokensFrom(src, ln + 1, acc \o TokensOfLine(src[ln], ln))

TokensOf(src) == TokensFrom(src, 1, <<>>)

RECURSIVE AppendAll(_, _)
AppendAll(seq, extra) ==
  IF Len(extra) = 0 THEN seq
  ELSE AppendAll(IF MutNoDedup THEN Append(seq, extra[1])
                 ELSE AppendUnique(seq, extra[1]),
                 SubSeq(extra, 2, Len(extra)))

RECURSIVE PrecedingStep(_, _, _, _)
PrecedingStep(toks, k, wantLine, invs) ==
  IF k < 1 THEN invs
  ELSE IF (toks[k].kind = "comment"
           /\ (MutInlinePreceding \/ toks[k].standalone)
           /\ (MutPrecedingAcrossBlank \/ (toks[k].line + 1 = wantLine)))
       THEN PrecedingStep(toks, k - 1, toks[k].line,
                          AppendAll(invs, CollectIds(toks[k].text)))
       ELSE invs

RECURSIVE FirstBrace(_, _)
FirstBrace(toks, b) ==
  IF b > Len(toks) THEN 0
  ELSE IF (toks[b].kind = "punct" /\ toks[b].text = <<"{">>) THEN b
  ELSE FirstBrace(toks, b + 1)

RECURSIVE BodyCollect(_, _, _, _, _)
BodyCollect(toks, c, first, lastLine, invs) ==
  IF c > Len(toks) THEN invs
  ELSE IF (toks[c].kind = "comment" /\ (MutBodyInline \/ toks[c].standalone)
           /\ (first \/ toks[c].line = lastLine + 1))
       THEN BodyCollect(toks, c + 1, FALSE, toks[c].line,
                        AppendAll(invs, CollectIds(toks[c].text)))
       ELSE invs

RECURSIVE BodyAllStandalone(_, _, _)
BodyAllStandalone(toks, c, invs) ==
  IF c > Len(toks) THEN invs
  ELSE IF (toks[c].kind = "comment" /\ toks[c].standalone)
       THEN BodyAllStandalone(toks, c + 1,
                              AppendAll(invs, CollectIds(toks[c].text)))
       ELSE BodyAllStandalone(toks, c + 1, invs)

BodyIds(toks, i, invs) ==
  IF MutIgnoreBody THEN invs
  ELSE LET b == FirstBrace(toks, i + 2)
       IN IF b = 0 THEN invs
          ELSE IF MutBodyLaterBlocks THEN BodyAllStandalone(toks, b + 1, invs)
          ELSE BodyCollect(toks, b + 1, TRUE, 0, invs)

RECURSIVE ScanFrom(_, _, _)
ScanFrom(toks, i, acc) ==
  IF i > Len(toks) THEN acc
  ELSE IF (toks[i].kind = "ident" /\ toks[i].text = TestKw
           /\ i + 1 <= Len(toks) /\ toks[i+1].kind = "str")
       THEN LET title == toks[i+1].text
                titleIds == IF MutIgnoreTitle THEN <<>> ELSE CollectIds(title)
                invs1 == IF MutFieldOrder
                        THEN BodyIds(toks, i, <<>>)
                        ELSE PrecedingStep(toks, i - 1, toks[i].line, titleIds)
                invs2 == IF MutFieldOrder
                        THEN PrecedingStep(toks, i - 1, toks[i].line, invs1)
                        ELSE BodyIds(toks, i, invs1)
                invs3 == IF MutFieldOrder THEN AppendAll(invs2, titleIds) ELSE invs2
                info == [title |-> title, line |-> toks[i].line, invs |-> invs3]
            IN ScanFrom(toks, i + 2, Append(acc, info))
       ELSE ScanFrom(toks, i + 1, acc)

ScanTests(toks) == ScanFrom(toks, 1, <<>>)

(* ---------------- finite fixture sources ---------------- *)

Sources == <<
  <<>>,
  << TestLine("valid_one") >>,
  << TestLine("valid_two") >>,
  << TestLine("valid_dup") >>,
  << TestLine("valid_punct") >>,
  << TestLine("valid_zero") >>,
  << TestLine("valid_mixed") >>,
  << TestLine("valid_suffix") >>,
  << TestLine("nm_bare") >>,
  << TestLine("nm_trail") >>,
  << TestLine("nm_prefix") >>,
  << TestLine("nm_embed") >>,
  << TestLine("nm_underscore") >>,
  << TestLine("nm_lower") >>,
  << TestLine("nm_double") >>,
  << TestLine("nm_dot") >>,
  << TestLine("plain") >>,
  << CommentLine("valid_comment"), TestLine("plain") >>,
  << CommentLine("valid_comment"), Blank, TestLine("plain") >>,
  << InlineLine("valid_comment"), TestLine("plain") >>,
  << CommentLine("valid_one"), CommentLine("valid_comment"), TestLine("plain") >>,
  << CommentLine("nm_trail"), TestLine("plain") >>,
  << CommentLine("nm_lower"), CommentLine("valid_comment"), TestLine("plain") >>,
  << TestLine("plain"), CommentLine("valid_comment") >>,
  << TestLine("plain"), CommentLine("plain2"), CommentLine("valid_comment") >>,
  << TestLine("plain"), CodeLine, CommentLine("valid_comment") >>,
  << TestLine("plain"), CommentLine("valid_comment"), Blank, CommentLine("valid_two") >>,
  << TestLine("plain"), Blank, CommentLine("valid_comment") >>,
  << TestLine("plain"), InlineLine("valid_comment") >>,
  << TestLine("plain"), CommentLine("nm_underscore") >>,
  << TestLine("valid_one"), CommentLine("valid_comment") >>,
  << CommentLine("valid_one"), TestLine("plain"), CommentLine("valid_comment") >>,
  << TestLine("valid_one"), TestLine("valid_two") >>,
  << CommentLine("valid_one"), TestLine("plain"), TestLine("plain") >>,
  << CommentLine("decoy") >>,
  << TestLine("plain"), Blank, Blank >>,
  << CommentLine("valid_two"), Blank, CommentLine("valid_comment"), TestLine("plain") >>,
  << TestTailLine("plain", "valid_comment") >>,
  << TestTailLine("valid_one", "valid_comment") >>,
  << TestTailLine("plain", "valid_comment"), CommentLine("valid_two") >>,
  << CommentLine("valid_one"), TestLine("valid_one") >>,
  << TestLine("valid_one"), CommentLine("valid_one") >>,
  << CommentLine("valid_one"), TestLine("plain"), CommentLine("valid_one") >>,
  << TestLine("plain"), CommentLine("valid_one"), CommentLine("valid_one") >>,
  << CommentLine("valid_one"), CommentLine("valid_one"), TestLine("plain") >>,
  << CommentLine("valid_one"), TestLine("valid_comment"), CommentLine("valid_two") >>,
  << TestLine("plain"), CommentLine("valid_comment"), CommentLine("valid_two") >>
>>

Total == Len(Sources)
SourceAt(i) == Sources[i + 1]

(* ---------------- independent line-level oracle ---------------- *)

(* ORACLE-BEGIN *)
(* Oracle-owned ordered id table, helpers and line-kind scan; by construction
   this block calls no implementation predicate or fixture character table. *)

OracleTextIdsSeq(lbl) ==
  CASE lbl = "valid_one" -> <<Id06>>
    [] lbl = "valid_two" -> <<Id01, Id11>>
    [] lbl = "valid_dup" -> <<Id10, Id01>>
    [] lbl = "valid_punct" -> <<Id02>>
    [] lbl = "valid_comment" -> <<Id04>>
    [] lbl = "valid_zero" -> <<Id0>>
    [] lbl = "valid_mixed" -> <<Id07>>
    [] lbl = "valid_suffix" -> <<Id17>>
    [] lbl = "decoy" -> <<Id01>>
    [] OTHER -> <<>>

SetOf(s) == { s[i] : i \in 1..Len(s) }

NoDup(s) == Len(s) = Cardinality(SetOf(s))

OAppendUnique(seq, id) ==
  IF id \in SetOf(seq) THEN seq ELSE Append(seq, id)

RECURSIVE OAppendAll(_, _)
OAppendAll(seq, extra) ==
  IF Len(extra) = 0 THEN seq
  ELSE OAppendAll(OAppendUnique(seq, extra[1]),
                  SubSeq(extra, 2, Len(extra)))

RECURSIVE PrecAcc(_, _, _)
PrecAcc(s, q, acc) ==
  IF q < 1 THEN acc
  ELSE IF s[q].kind = "comment"
       THEN PrecAcc(s, q - 1,
                    OAppendAll(acc, OracleTextIdsSeq(s[q].label)))
       ELSE acc

PrecedingExpected(s, p) == PrecAcc(s, p - 1, <<>>)

RECURSIVE FirstNonBlank(_, _)
FirstNonBlank(s, q) ==
  IF q > Len(s) THEN 0
  ELSE IF s[q].kind /= "blank" THEN q
  ELSE FirstNonBlank(s, q + 1)

RECURSIVE BodyAcc(_, _, _)
BodyAcc(s, q, acc) ==
  IF q > Len(s) THEN acc
  ELSE IF s[q].kind = "comment"
       THEN BodyAcc(s, q + 1,
                    OAppendAll(acc, OracleTextIdsSeq(s[q].label)))
       ELSE acc

BodyExpected(s, p) ==
  IF p >= 1 /\ p <= Len(s) /\ "tail" \in DOMAIN s[p] THEN
    <<>>
  ELSE
    LET q == FirstNonBlank(s, p + 1)
    IN IF q = 0 THEN <<>>
       ELSE IF s[q].kind = "comment" THEN BodyAcc(s, q, <<>>)
       ELSE <<>>

TitleExpected(s, p) ==
  IF p >= 1 /\ p <= Len(s) /\ s[p].kind = "test"
  THEN OracleTextIdsSeq(s[p].label)
  ELSE <<>>

ExpectedIds(s, p) ==
  OAppendAll(OAppendAll(TitleExpected(s, p), PrecedingExpected(s, p)),
             BodyExpected(s, p))

RECURSIVE OracleFrom(_, _, _)
OracleFrom(s, p, acc) ==
  IF p > Len(s) THEN acc
  ELSE IF s[p].kind = "test"
       THEN LET ids == IF MutWrongOracle
                       THEN Append(ExpectedIds(s, p), Id99)
                       ELSE ExpectedIds(s, p)
            IN OracleFrom(s, p + 1, Append(acc, [line |-> p, ids |-> ids]))
       ELSE OracleFrom(s, p + 1, acc)

OracleScan(s) == OracleFrom(s, 1, <<>>)

TestLineCount(s) == Cardinality({ i \in 1..Len(s) : s[i].kind = "test" })
(* ORACLE-END *)

(* ---------------- state machine over the fixture table ---------------- *)

VARIABLES
  idx,
  src,
  toks,
  tests

vars == <<idx, src, toks, tests>>

Init ==
  LET s == SourceAt(0)
  IN /\ idx = 0
     /\ src = s
     /\ toks = TokensOf(s)
     /\ tests = ScanTests(toks)

Next ==
  LET nx == (idx + 1) % Total
      s == SourceAt(nx)
  IN /\ idx' = nx
     /\ src' = s
     /\ toks' = TokensOf(s)
     /\ tests' = ScanTests(toks')

Spec == Init /\ [][Next]_vars

TypeOk ==
  /\ idx \in 0..(Total - 1)
  /\ src = SourceAt(idx)
  /\ toks = TokensOf(src)
  /\ tests = ScanTests(toks)

TestDetection ==
  Len(tests) = TestLineCount(src)

TitleIdCounted ==
  \A k \in 1..Len(tests) :
    SetOf(TitleExpected(src, tests[k].line)) \subseteq SetOf(tests[k].invs)

PrecedingCommentIdCounted ==
  \A k \in 1..Len(tests) :
    SetOf(PrecedingExpected(src, tests[k].line)) \subseteq SetOf(tests[k].invs)

BodyCommentIdCounted ==
  \A k \in 1..Len(tests) :
    SetOf(BodyExpected(src, tests[k].line)) \subseteq SetOf(tests[k].invs)

NearMissRejected ==
  \A i \in 1..Len(NearMissLabels) :
    CollectIds(TextChars(NearMissLabels[i])) = <<>>

NoDuplicateIds ==
  \A k \in 1..Len(tests) : NoDup(tests[k].invs)

OracleAgreement ==
  LET os == OracleScan(src)
  IN /\ Len(tests) = Len(os)
     /\ \A k \in 1..Len(tests) :
          /\ tests[k].line = os[k].line
          /\ tests[k].invs = os[k].ids

Inv ==
  /\ TypeOk
  /\ TestDetection
  /\ TitleIdCounted
  /\ PrecedingCommentIdCounted
  /\ BodyCommentIdCounted
  /\ NearMissRejected
  /\ NoDuplicateIds
  (* oracle-load-bearing-clause *)
  /\ OracleAgreement
==============================================================================
