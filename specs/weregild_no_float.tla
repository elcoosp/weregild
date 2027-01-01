--------------------------- MODULE weregild_no_float ---------------------------
(*
  Token-level TLA+ model of weregild's G0 no-float gate (WER-10):
  weregild.gates/main.blood's byte scanner scan.

  Modelled faithfully from weregild.gates/main.blood:
    is_ident_start(c): ASCII letter or underscore; is_ident_cont(c):
      ident start or digit;
    scan(src): walks the bytes left to right:
      - "//" starts a line comment that ends at the newline (or EOF);
      - a double-quoted string skips the byte after a backslash (\" or \\)
        and otherwise runs to the next quote (or EOF), newlines included;
      - r#" ... "# is a raw string ended by the first quote-hash pair (or EOF);
      - otherwise an identifier is the maximal run of ident-cont bytes from an
        ident start, and it is reported iff the whole identifier equals one of
        FLOATING_TOKENS = f32, f64, to_f32, to_f64, from_f32, from_f64.
      Every occurrence is reported, in source order, duplicates preserved.

  Finite abstraction:
    Chars uses symbolic characters: QT ("), BS (\), SL (/), NL (newline),
    CR (carriage return), HS (#), SP (space), "=", ".", "(", ")", "_", ASCII
    letters and digits. A table of 36 source fixtures covers: bare and all six
    forbidden tokens, duplicate occurrences, prefix/suffix/embedded/underscore/
    mixed-case/digit near-miss identifiers, digit-adjacent tokens, punctuation
    boundaries, // comments (with and without newline, three slashes, a quote
    inside, CR not ending the comment), a single slash not being a comment,
    strings (basic, sentence, escaped quote, escaped backslash, multiline,
    unterminated), raw strings (basic, inner quote, inner quote then code,
    unterminated, r# not followed by a quote), and combined comment/string/code
    sources.

  Independent oracle:
    OracleHits maps every fixture label to its expected hit sequence by hand,
    without running the byte scanner (fixture expectations from the real
    scanner's rules above). OracleIdentHit is the forbidden-token membership
    test over a finite candidate identifier set (forbidden tokens plus near
    misses), independent of MatchLabel. MutWrongOracle appends a bogus "f64"
    expectation to the clean fixture, proving agreement is not an identity copy.

  Main config checks:
    TypeOk                    : cursor, fixture and hits stay in sync
    OracleAgreement           : hits equal the independent OracleHits table
    CommentSkipped            : comment-only fixtures produce no hit
    StringSkipped             : string-only fixtures produce no hit
    RawStringSkipped          : raw-string-only fixtures produce no hit
    NearMissRejected          : near-miss identifier fixtures produce no hit
    CommentTerminatesAtNewline: code after // on the next line is flagged
    SlashNotComment           : a single slash does not hide a token
    EscapedQuoteStaysInString : an escaped quote does not end the string
    IdentDecisionExact        : over the candidate identifier set, a token is
                                reported iff it is exactly forbidden
    Inv                       : conjunction of the above

  Mutants flip one scanner/oracle defect at a time and must violate Inv:
    MutNoCommentSkip          : // comments are not skipped
    MutNoStringSkip           : double-quoted strings are not skipped
    MutNoEscapeSkip           : backslash does not escape the next string byte
    MutNoRawStringSkip        : raw strings are not skipped
    MutAcceptNearMiss         : containment replaces exact token equality
    MutCaseInsensitive        : tokens match case-insensitively
    MutCommentAcrossNewline   : a line comment runs past the newline to EOF
    MutSingleSlashComment     : a single slash starts a line comment
    MutWrongOracle            : the independent oracle gains a bogus hit
*)
EXTENDS Naturals, Sequences, FiniteSets

CONSTANTS
  MutNoCommentSkip,
  MutNoStringSkip,
  MutNoEscapeSkip,
  MutNoRawStringSkip,
  MutAcceptNearMiss,
  MutCaseInsensitive,
  MutCommentAcrossNewline,
  MutSingleSlashComment,
  MutWrongOracle

QT == <<"QT">>
BS == <<"BS">>
SL == <<"SL">>
NL == <<"NL">>
CR == <<"CR">>
HS == <<"HS">>
SP == <<"SP">>

TokF32 == <<"f","3","2">>
TokF64 == <<"f","6","4">>
TokToF32 == <<"t","o","_","f","3","2">>
TokToF64 == <<"t","o","_","f","6","4">>
TokFromF32 == <<"f","r","o","m","_","f","3","2">>
TokFromF64 == <<"f","r","o","m","_","f","6","4">>

UpperLetters == {"A","B","C","D","E","F","G","H","I","J","K","L","M",
                 "N","O","P","Q","R","S","T","U","V","W","X","Y","Z"}
LowerLetters == {"a","b","c","d","e","f","g","h","i","j","k","l","m",
                 "n","o","p","q","r","s","t","u","v","w","x","y","z"}
DigitChars == {"0","1","2","3","4","5","6","7","8","9"}

IsIdentStart(c) == c \in UpperLetters \/ c \in LowerLetters \/ c = "_"
IsIdentCont(c) == IsIdentStart(c) \/ c \in DigitChars

ForbiddenTokenSet == {TokF32, TokF64, TokToF32, TokToF64, TokFromF32, TokFromF64}

CandidateTokens ==
  {TokF32, TokF64, TokToF32, TokToF64, TokFromF32, TokFromF64,
   TokF64 \o <<"x">>, <<"x">> \o TokF64,
   TokF32 \o <<"_">>, <<"_">> \o TokF32,
   TokF64 \o <<"_","e","x","t","r","a">>,
   TokToF64 \o <<"x">>,
   <<"m","y","_">> \o TokToF64,
   TokFromF32 \o <<"_">>,
   <<"F","6","4">>, <<"F","3","2">>,
   <<"T","o","_","f","6","4">>, <<"F","R","O","M","_","F","6","4">>,
   <<"f","_","6","4">>, <<"f","3">>, <<"6","4">>,
   TokF64 \o TokF64}

OracleIdentHit(tok) == tok \in ForbiddenTokenSet

Lower(c) ==
  IF c = "F" THEN "f"
  ELSE IF c = "T" THEN "t"
  ELSE IF c = "O" THEN "o"
  ELSE IF c = "R" THEN "r"
  ELSE IF c = "M" THEN "m"
  ELSE IF c = "A" THEN "a"
  ELSE IF c = "S" THEN "s"
  ELSE c

Fold(tok) == [p \in 1..Len(tok) |-> Lower(tok[p])]

RECURSIVE Contains(_, _)
Contains(seq, sub) ==
  IF Len(seq) < Len(sub) THEN FALSE
  ELSE IF SubSeq(seq, 1, Len(sub)) = sub THEN TRUE
  ELSE Contains(Tail(seq), sub)

ExactLabel(tok) ==
  IF tok = TokF32 THEN "f32"
  ELSE IF tok = TokF64 THEN "f64"
  ELSE IF tok = TokToF32 THEN "to_f32"
  ELSE IF tok = TokToF64 THEN "to_f64"
  ELSE IF tok = TokFromF32 THEN "from_f32"
  ELSE IF tok = TokFromF64 THEN "from_f64"
  ELSE ""

ContainsLabel(tok) ==
  IF Contains(tok, TokF32) THEN "f32"
  ELSE IF Contains(tok, TokF64) THEN "f64"
  ELSE IF Contains(tok, TokToF32) THEN "to_f32"
  ELSE IF Contains(tok, TokToF64) THEN "to_f64"
  ELSE IF Contains(tok, TokFromF32) THEN "from_f32"
  ELSE IF Contains(tok, TokFromF64) THEN "from_f64"
  ELSE ""

MatchLabel(tok) ==
  IF MutAcceptNearMiss THEN ContainsLabel(tok)
  ELSE IF MutCaseInsensitive THEN ExactLabel(Fold(tok))
  ELSE ExactLabel(tok)

HitAppend(acc, tok) ==
  IF MatchLabel(tok) = "" THEN acc ELSE Append(acc, MatchLabel(tok))

IsLineCommentAt(buf, i) == i + 1 <= Len(buf) /\ buf[i] = "SL" /\ buf[i+1] = "SL"

IsRawAt(buf, i) == i + 2 <= Len(buf) /\ buf[i] = "r" /\ buf[i+1] = "HS" /\ buf[i+2] = "QT"

RECURSIVE SkipComment(_, _),
          SkipStringBody(_, _),
          SkipRawBody(_, _),
          IdentEnd(_, _),
          ScanFrom(_, _, _)

SkipComment(buf, i) ==
  IF i > Len(buf) THEN i
  ELSE IF buf[i] = "NL" /\ ~MutCommentAcrossNewline THEN i
  ELSE SkipComment(buf, i + 1)

SkipString(buf, i) == SkipStringBody(buf, i + 1)

SkipStringBody(buf, i) ==
  IF i > Len(buf) THEN i
  ELSE IF buf[i] = "QT" THEN i + 1
  ELSE IF buf[i] = "BS" /\ ~MutNoEscapeSkip THEN SkipStringBody(buf, i + 2)
  ELSE SkipStringBody(buf, i + 1)

SkipRaw(buf, i) == SkipRawBody(buf, i + 3)

SkipRawBody(buf, i) ==
  IF i + 1 > Len(buf) THEN i + 2
  ELSE IF buf[i] = "QT" /\ buf[i+1] = "HS" THEN i + 2
  ELSE SkipRawBody(buf, i + 1)

IdentEnd(buf, i) ==
  IF i <= Len(buf) /\ IsIdentCont(buf[i]) THEN IdentEnd(buf, i + 1) ELSE i

ScanFrom(buf, i, acc) ==
  IF i > Len(buf) THEN acc
  ELSE IF IsLineCommentAt(buf, i) /\ ~MutNoCommentSkip
       THEN ScanFrom(buf, SkipComment(buf, i), acc)
  ELSE IF MutSingleSlashComment /\ buf[i] = "SL"
       THEN ScanFrom(buf, SkipComment(buf, i), acc)
  ELSE IF buf[i] = "QT" /\ ~MutNoStringSkip
       THEN ScanFrom(buf, SkipString(buf, i), acc)
  ELSE IF IsRawAt(buf, i) /\ ~MutNoRawStringSkip
       THEN ScanFrom(buf, SkipRaw(buf, i), acc)
  ELSE IF IsIdentStart(buf[i])
       THEN LET j == IdentEnd(buf, i)
            IN LET tok == SubSeq(buf, i, j - 1)
               IN ScanFrom(buf, j, HitAppend(acc, tok))
  ELSE ScanFrom(buf, i + 1, acc)

Scan(src) == ScanFrom(src, 1, <<>>)

Fixtures == <<
  [lbl |-> "empty",
   src |-> <<>>],
  [lbl |-> "clean",
   src |-> <<"l","e","t">> \o SP \o <<"x">> \o SP \o <<"=">> \o SP \o <<"1">>],
  [lbl |-> "bare_f64",
   src |-> TokF64],
  [lbl |-> "bare_f32",
   src |-> TokF32],
  [lbl |-> "all_six",
   src |-> TokF32 \o SP \o TokF64 \o SP \o TokToF32 \o SP \o
             TokToF64 \o SP \o TokFromF32 \o SP \o TokFromF64],
  [lbl |-> "duplicate_hits",
   src |-> TokF64 \o NL \o TokF32 \o NL \o TokF64],
  [lbl |-> "near_prefix",
   src |-> TokF64 \o <<"x">> \o SP \o TokF32 \o <<"x">> \o SP \o
             TokToF64 \o <<"x">> \o SP \o TokFromF32 \o <<"x">>],
  [lbl |-> "near_suffix",
   src |-> <<"x">> \o TokF64 \o SP \o <<"m","y","_">> \o TokToF64 \o SP \o
             <<"_">> \o TokF64 \o SP \o TokF32 \o <<"_">>],
  [lbl |-> "near_embedded",
   src |-> <<"a","f","f","6","4">> \o SP \o TokToF64 \o <<"_","e","x","t","r","a">> \o SP \o
             TokFromF64 \o <<"_","f","n">>],
  [lbl |-> "near_case",
   src |-> <<"F","6","4">> \o SP \o <<"F","3","2">> \o SP \o
             <<"T","O","_","F","6","4">> \o SP \o <<"F","R","O","M","_","F","6","4">>],
  [lbl |-> "near_partial",
   src |-> <<"f","3">> \o SP \o <<"f","6">> \o SP \o <<"t","o","_","f">> \o SP \o
             <<"f","r","o","m","_">> \o SP \o <<"6","4">>],
  [lbl |-> "bare_r",
   src |-> <<"r">>],
  [lbl |-> "digit_adjacent",
   src |-> <<"1">> \o TokF64],
  [lbl |-> "ident_dot",
   src |-> TokF64 \o <<".">> \o <<"x">>],
  [lbl |-> "ident_parens",
   src |-> <<"(">> \o TokF32 \o <<")">>],
  [lbl |-> "comment_only",
   src |-> SL \o SL \o SP \o TokF64],
  [lbl |-> "comment_then_code",
   src |-> SL \o SL \o SP \o TokF32 \o NL \o TokF64],
  [lbl |-> "comment_no_newline",
   src |-> <<"l","e","t">> \o SP \o <<"x">> \o SP \o <<"=">> \o SP \o <<"1">> \o SP \o SL \o SL \o SP \o TokF64],
  [lbl |-> "comment_three_slash",
   src |-> SL \o SL \o SL \o SP \o TokF64],
  [lbl |-> "comment_quote_inside",
   src |-> SL \o SL \o SP \o QT \o SP \o TokF64 \o NL \o TokF32],
  [lbl |-> "comment_cr_continues",
   src |-> SL \o SL \o SP \o TokF64 \o CR \o TokF32 \o NL \o TokF64],
  [lbl |-> "single_slash",
   src |-> SL \o SP \o TokF64],
  [lbl |-> "string_basic",
   src |-> QT \o TokF64 \o QT],
  [lbl |-> "string_sentence",
   src |-> <<"l","e","t">> \o SP \o <<"s">> \o SP \o <<"=">> \o SP \o QT \o TokToF64 \o SP \o TokF32 \o QT],
  [lbl |-> "string_escape_quote",
   src |-> QT \o <<"a">> \o BS \o QT \o SP \o TokF64 \o QT],
  [lbl |-> "string_escape_backslash",
   src |-> QT \o <<"a">> \o BS \o BS \o QT \o SP \o TokF64],
  [lbl |-> "string_then_code",
   src |-> QT \o TokF64 \o QT \o SP \o TokF32],
  [lbl |-> "string_unterminated",
   src |-> <<"l","e","t">> \o SP \o <<"s">> \o SP \o <<"=">> \o SP \o QT \o TokF64],
  [lbl |-> "string_spanning_newline",
   src |-> QT \o TokF64 \o NL \o TokF32 \o QT \o TokF64],
  [lbl |-> "raw_basic",
   src |-> <<"r">> \o HS \o QT \o TokF64 \o QT \o HS],
  [lbl |-> "raw_then_code",
   src |-> <<"r">> \o HS \o QT \o TokF32 \o QT \o HS \o SP \o TokF64],
  [lbl |-> "raw_inner_quote_f64",
   src |-> <<"r">> \o HS \o QT \o <<"a">> \o QT \o SP \o TokF64 \o SP \o QT \o HS],
  [lbl |-> "raw_inner_quote_then_code",
   src |-> <<"r">> \o HS \o QT \o TokF64 \o QT \o <<"x">> \o QT \o HS \o SP \o TokToF64],
  [lbl |-> "raw_unterminated",
   src |-> <<"r">> \o HS \o QT \o TokF64],
  [lbl |-> "raw_like_not_raw",
   src |-> <<"r">> \o HS \o SP \o QT \o TokF64 \o QT],
  [lbl |-> "r_hash_ident_then_code",
   src |-> <<"r">> \o HS \o TokF64],
  [lbl |-> "combo",
   src |-> SL \o SL \o SP \o QT \o TokF64 \o NL \o QT \o TokF32 \o QT \o SP \o TokToF64]
>>

PureOracleHits(lbl) ==
  CASE lbl = "empty" -> <<>>
    [] lbl = "clean" -> <<>>
    [] lbl = "bare_f64" -> <<"f64">>
    [] lbl = "bare_f32" -> <<"f32">>
    [] lbl = "all_six" -> <<"f32", "f64", "to_f32", "to_f64", "from_f32", "from_f64">>
    [] lbl = "duplicate_hits" -> <<"f64", "f32", "f64">>
    [] lbl = "near_prefix" -> <<>>
    [] lbl = "near_suffix" -> <<>>
    [] lbl = "near_embedded" -> <<>>
    [] lbl = "near_case" -> <<>>
    [] lbl = "near_partial" -> <<>>
    [] lbl = "bare_r" -> <<>>
    [] lbl = "digit_adjacent" -> <<"f64">>
    [] lbl = "ident_dot" -> <<"f64">>
    [] lbl = "ident_parens" -> <<"f32">>
    [] lbl = "comment_only" -> <<>>
    [] lbl = "comment_then_code" -> <<"f64">>
    [] lbl = "comment_no_newline" -> <<>>
    [] lbl = "comment_three_slash" -> <<>>
    [] lbl = "comment_quote_inside" -> <<"f32">>
    [] lbl = "comment_cr_continues" -> <<"f64">>
    [] lbl = "single_slash" -> <<"f64">>
    [] lbl = "string_basic" -> <<>>
    [] lbl = "string_sentence" -> <<>>
    [] lbl = "string_escape_quote" -> <<>>
    [] lbl = "string_escape_backslash" -> <<"f64">>
    [] lbl = "string_then_code" -> <<"f32">>
    [] lbl = "string_unterminated" -> <<>>
    [] lbl = "string_spanning_newline" -> <<"f64">>
    [] lbl = "raw_basic" -> <<>>
    [] lbl = "raw_then_code" -> <<"f64">>
    [] lbl = "raw_inner_quote_f64" -> <<>>
    [] lbl = "raw_inner_quote_then_code" -> <<"to_f64">>
    [] lbl = "raw_unterminated" -> <<>>
    [] lbl = "raw_like_not_raw" -> <<>>
    [] lbl = "r_hash_ident_then_code" -> <<"f64">>
    [] lbl = "combo" -> <<"to_f64">>
    [] TRUE -> <<"bogus-fixture-label">>

OracleHits(lbl) ==
  IF MutWrongOracle /\ lbl = "clean"
  THEN Append(PureOracleHits(lbl), "f64")
  ELSE PureOracleHits(lbl)

Labels == [p \in 1..Len(Fixtures) |-> Fixtures[p].lbl]

VARIABLES idx, hits
vars == <<idx, hits>>

Init == idx = 1 /\ hits = Scan(Fixtures[1].src)

Next ==
  /\ idx' = (IF idx < Len(Fixtures) THEN idx + 1 ELSE 1)
  /\ hits' = Scan(Fixtures[idx'].src)

Spec == Init /\ [][Next]_vars

Cur == Fixtures[idx]
CurLbl == Cur.lbl

CommentSkippedLabels == {"comment_only", "comment_no_newline", "comment_three_slash"}
StringSkippedLabels ==
  {"string_basic", "string_sentence", "string_escape_quote",
   "string_unterminated"}
RawStringSkippedLabels ==
  {"raw_basic", "raw_inner_quote_f64", "raw_unterminated", "raw_like_not_raw"}
NearMissLabels ==
  {"near_prefix", "near_suffix", "near_embedded", "near_case", "near_partial", "bare_r"}

TypeOk ==
  /\ idx \in 1..Len(Fixtures)
  /\ hits = Scan(Cur.src)

OracleAgreement == hits = OracleHits(CurLbl)

CommentSkipped == CurLbl \in CommentSkippedLabels => hits = <<>>

StringSkipped == CurLbl \in StringSkippedLabels => hits = <<>>

RawStringSkipped == CurLbl \in RawStringSkippedLabels => hits = <<>>

NearMissRejected == CurLbl \in NearMissLabels => hits = <<>>

CommentTerminatesAtNewline == CurLbl = "comment_then_code" => hits = <<"f64">>

SlashNotComment == CurLbl = "single_slash" => hits = <<"f64">>

EscapedQuoteStaysInString == CurLbl = "string_escape_quote" => hits = <<>>

IdentDecisionExact ==
  \A tok \in CandidateTokens : (MatchLabel(tok) # "") = OracleIdentHit(tok)

Inv ==
  /\ TypeOk
  /\ OracleAgreement
  /\ CommentSkipped
  /\ StringSkipped
  /\ RawStringSkipped
  /\ NearMissRejected
  /\ CommentTerminatesAtNewline
  /\ SlashNotComment
  /\ EscapedQuoteStaysInString
  /\ IdentDecisionExact

=============================================================================
