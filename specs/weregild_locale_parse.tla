----------------------- MODULE weregild_locale_parse -----------------------
(*
  Protocol-level TLA+ model of weregild locale-aware amount parsing (WER-32).

  Modelled from weregild/format.blood (parse_money) and weregild/money.blood:

    - a finite locale table: en-US (dot decimal, Latin grouping),
      fr-FR and de-CH (comma decimal, Latin grouping), hi-IN (dot decimal,
      Indian grouping) and ar-EG (dot decimal, Latin grouping);
    - a finite currency table: EUR (2 minor units, code "EUR", symbol
      "EURS") and KWD (3 minor units, code "KWD", symbol "KWDS");
    - amounts are finite token sequences over abstract atoms: ASCII digits
      "0".."9"; Arabic-Indic "ar0".."ar9", Extended Arabic-Indic
      "fa0".."fa9", Devanagari "dev0".."dev9" and fullwidth "fw0".."fw9"
      digits; the decimal tokens DOT and COMMA; grouping tokens SP, NBSP,
      NNBSP, APOS, RSQ, ATHOU and the non-decimal separator; the Arabic
      decimal token ADEC; the space-like trim tokens LRM/RLM; signs; and
      currency markers ("EUR", "KWD", "EURS", "KWDS" and foreign markers
      "USD", "US$", "GBP", "JPY");
    - the implementation model mirrors parse_money: trim space-like tokens,
      strip a single leading or trailing currency code or symbol, normalise
      non-ASCII digits and ADEC to ASCII, split at the locale decimal token,
      require well-formed groups of one kind (Latin: first group 1..3 digits,
      later groups 3; Indian: first group 1..2 digits, middle groups 2, last
      group 3), require ASCII digits in the fraction, and compute the exact
      minor-unit value; non-zero digits beyond the currency's minor unit fail
      Inexact, and every other malformed input fails Malformed.

  Independent oracle (never calls an implementation predicate):
    OracleClassify trims, strips one marker, normalises, splits, rebuilds the
    integer and fraction digit lists, validates group lengths from a
    group-length list and a single-kind check, computes the value by explicit
    positional weights and checks extra fraction digits individually. The
    WrongOracle flag perturbs an accepted oracle value so the
    mutant-oracle-non-identity config proves the oracle is not an identity
    copy of the implementation.

  Main config checks:
    TypeOk                  : state domains and bounds
    OracleAgreement         : parsed status equals oracle status and an
                              accepted value equals the oracle value
    AcceptedValuesExact     : every accepted parse equals the exact oracle
                              minor value
    DigitsNormalized        : parsing an input equals parsing its ASCII digit
                              mirror, so non-ASCII digits normalise exactly
    BadGroupingRejected     : malformed-grouping inputs fail Malformed
    ForeignMarkerRejected   : foreign currency markers fail Malformed
    RepeatedMarkerRejected  : repeated currency markers fail Malformed
    EmptyRejected           : empty, sign-only and marker-only inputs fail
                              Malformed
    InexactOnExtraDigits    : an oracle Inexact (non-zero sub-minor digits)
                              input fails Inexact, never rounds
    MarkerStripped          : one leading or trailing own-currency marker is
                              stripped and the result agrees with the oracle
    MarkerForeignRejected   : another currency's marker fails Malformed
    Inv                     : conjunction of the above

  Mutants flip one flag at a time and must fail:
    BadGroupingAccepted      : grouping width checks are skipped
    ForeignMarkerAccepted    : any currency marker is stripped
    RepeatedMarkerAccepted   : every matching marker is stripped
    WrongDigits              : non-ASCII digits normalise to the wrong digit
    SubMinorRounds           : sub-minor digits are rounded instead of Inexact
    WrongOracle              : the independent oracle value is off by one
    TrimRegressed            : the implementation trim table drops NBSP/NNBSP
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  BadGroupingAccepted,
  ForeignMarkerAccepted,
  RepeatedMarkerAccepted,
  WrongDigits,
  SubMinorRounds,
  WrongOracle,
  TrimRegressed

(* ---------------- finite locales, currencies and token tables ------------- *)

Locales == <<"en-US", "fr-FR", "de-CH", "hi-IN", "ar-EG">>
Currencies == <<"EUR", "KWD">>

AsciiDigits == <<"0", "1", "2", "3", "4", "5", "6", "7", "8", "9">>
ArDigits == <<"ar0", "ar1", "ar2", "ar3", "ar4", "ar5", "ar6", "ar7", "ar8", "ar9">>
FaDigits == <<"fa0", "fa1", "fa2", "fa3", "fa4", "fa5", "fa6", "fa7", "fa8", "fa9">>
DevDigits == <<"dev0", "dev1", "dev2", "dev3", "dev4", "dev5", "dev6", "dev7", "dev8", "dev9">>
FwDigits == <<"fw0", "fw1", "fw2", "fw3", "fw4", "fw5", "fw6", "fw7", "fw8", "fw9">>

AsciiDigitSet == {AsciiDigits[i] : i \in 1..10}
ArDigitSet == {ArDigits[i] : i \in 1..10}
FaDigitSet == {FaDigits[i] : i \in 1..10}
DevDigitSet == {DevDigits[i] : i \in 1..10}
FwDigitSet == {FwDigits[i] : i \in 1..10}
NonAsciiDigitTokens == ArDigitSet \cup FaDigitSet \cup DevDigitSet \cup FwDigitSet

ImplTrimTokens == {"SP", "NBSP", "NNBSP", "LRM", "RLM"}
OracleTrimTokens == {"SP", "NBSP", "NNBSP", "LRM", "RLM"}
ImplTrimTable == IF TrimRegressed THEN {"SP"} ELSE ImplTrimTokens
MarkerTokens == {"EUR", "KWD", "EURS", "KWDS", "USD", "US$", "GBP", "JPY"}

IdxOf(seq, t) == CHOOSE i \in 1..Len(seq) : seq[i] = t

ImplSep(loc) ==
  IF loc = "fr-FR" \/ loc = "de-CH" THEN "COMMA" ELSE "DOT"

ImplIndian(loc) ==
  loc = "hi-IN"

ImplGroupOther(loc) ==
  IF ImplSep(loc) = "COMMA" THEN "DOT" ELSE "COMMA"

ImplGroupTokens(loc) ==
  {"SP", "NBSP", "NNBSP", "APOS", "RSQ", "ATHOU", ImplGroupOther(loc)}

ImplIsAsciiDigit(t) == t \in AsciiDigitSet
ImplIsGroupTok(loc, t) == t \in ImplGroupTokens(loc)
ImplIsTrimTok(t) == t \in ImplTrimTable

ImplDigitVal(t) == IdxOf(AsciiDigits, t) - 1
ImplAsciiDigit(d) == AsciiDigits[d + 1]

ImplNonAsciiDigitVal(t) ==
  IF t \in ArDigitSet THEN IdxOf(ArDigits, t) - 1
  ELSE IF t \in FaDigitSet THEN IdxOf(FaDigits, t) - 1
  ELSE IF t \in DevDigitSet THEN IdxOf(DevDigits, t) - 1
  ELSE IdxOf(FwDigits, t) - 1

ImplNormToken(t) ==
  IF t \in AsciiDigitSet THEN t
  ELSE IF t \in NonAsciiDigitTokens THEN
    ImplAsciiDigit((ImplNonAsciiDigitVal(t) + (IF WrongDigits THEN 1 ELSE 0)) % 10)
  ELSE IF t = "ADEC" THEN "DOT"
  ELSE t

ImplMinorUnits(cur) ==
  IF cur = "KWD" THEN 3 ELSE 2

ImplSymbol(cur) ==
  IF cur = "KWD" THEN "KWDS" ELSE "EURS"

ImplPow10(n) ==
  IF n <= 0 THEN 1
  ELSE IF n = 1 THEN 10
  ELSE IF n = 2 THEN 100
  ELSE IF n = 3 THEN 1000
  ELSE IF n = 4 THEN 10000
  ELSE IF n = 5 THEN 100000
  ELSE 1000000

(* ---------------- implementation: sequences, trimming, markers ------------ *)

RECURSIVE DropSeq(_, _)
DropSeq(s, k) ==
  IF k <= 0 THEN s
  ELSE IF Len(s) = 0 THEN <<>>
  ELSE DropSeq(Tail(s), k - 1)

RECURSIVE TakeSeq(_, _)
TakeSeq(s, k) ==
  IF k <= 0 THEN <<>>
  ELSE IF Len(s) = 0 THEN <<>>
  ELSE <<Head(s)>> \o TakeSeq(Tail(s), k - 1)

Slice(s, a, b) ==
  IF a > b THEN <<>> ELSE TakeSeq(DropSeq(s, a - 1), b - a + 1)

RECURSIVE ImplTrimL(_, _)
ImplTrimL(s, i) ==
  IF i > Len(s) THEN i
  ELSE IF ImplIsTrimTok(s[i]) THEN ImplTrimL(s, i + 1)
  ELSE i

RECURSIVE ImplTrimR(_, _)
ImplTrimR(s, i) ==
  IF i < 1 THEN i
  ELSE IF ImplIsTrimTok(s[i]) THEN ImplTrimR(s, i - 1)
  ELSE i

ImplTrim(s) ==
  LET a == ImplTrimL(s, 1)
      b == ImplTrimR(s, Len(s))
  IN Slice(s, a, b)

RECURSIVE ImplNormSeq(_)
ImplNormSeq(s) ==
  IF Len(s) = 0 THEN <<>>
  ELSE <<ImplNormToken(Head(s))>> \o ImplNormSeq(Tail(s))

ImplStripOne(s, cur) ==
  LET code == cur
      sym == ImplSymbol(cur)
      n == Len(s)
  IN IF n > 1 /\ s[1] = code THEN DropSeq(s, 1)
     ELSE IF n > 1 /\ s[1] = sym THEN DropSeq(s, 1)
     ELSE IF n > 1 /\ s[n] = code THEN TakeSeq(s, n - 1)
     ELSE IF n > 1 /\ s[n] = sym THEN TakeSeq(s, n - 1)
     ELSE s

ImplStripAny(s) ==
  LET n == Len(s)
  IN IF n > 1 /\ s[1] \in MarkerTokens THEN DropSeq(s, 1)
     ELSE IF n > 1 /\ s[n] \in MarkerTokens THEN TakeSeq(s, n - 1)
     ELSE s

RECURSIVE ImplStripRepeat(_, _)
ImplStripRepeat(s, cur) ==
  LET code == cur
      sym == ImplSymbol(cur)
      t == ImplTrim(s)
      n == Len(t)
  IN IF n > 1 /\ (t[1] = code \/ t[1] = sym) THEN ImplStripRepeat(DropSeq(t, 1), cur)
     ELSE IF n > 1 /\ (t[n] = code \/ t[n] = sym) THEN ImplStripRepeat(TakeSeq(t, n - 1), cur)
     ELSE t

ImplStrip(s, cur) ==
  IF RepeatedMarkerAccepted THEN ImplStripRepeat(s, cur)
  ELSE IF ForeignMarkerAccepted THEN ImplTrim(ImplStripAny(ImplTrim(s)))
  ELSE ImplStripOne(ImplTrim(s), cur)

RECURSIVE ImplCountToken(_, _, _)
ImplCountToken(s, tok, i) ==
  IF i > Len(s) THEN 0
  ELSE (IF s[i] = tok THEN 1 ELSE 0) + ImplCountToken(s, tok, i + 1)

RECURSIVE ImplFirstTokenIndex(_, _, _)
ImplFirstTokenIndex(s, tok, i) ==
  IF i > Len(s) THEN 0
  ELSE IF s[i] = tok THEN i
  ELSE ImplFirstTokenIndex(s, tok, i + 1)

RECURSIVE ImplAllDigits(_)
ImplAllDigits(s) ==
  IF Len(s) = 0 THEN TRUE
  ELSE ImplIsAsciiDigit(Head(s)) /\ ImplAllDigits(Tail(s))

RECURSIVE ImplDigitsAcc(_, _)
ImplDigitsAcc(s, acc) ==
  IF Len(s) = 0 THEN acc
  ELSE ImplDigitsAcc(Tail(s), acc * 10 + ImplDigitVal(Head(s)))

IntSt(ok, seen, ival, gl, gs, kind, west, ind) ==
  [ok |-> ok, seen |-> seen, ival |-> ival, groupLen |-> gl,
   groups |-> gs, kind |-> kind, westOk |-> west, indianOk |-> ind]

IntFail(st) ==
  [ok |-> FALSE, seen |-> st.seen, ival |-> 0, groupLen |-> 0,
   groups |-> 0, kind |-> "", westOk |-> FALSE, indianOk |-> FALSE]

RECURSIVE ImplScanInt(_, _, _)
ImplScanInt(loc, toks, st) ==
  IF Len(toks) = 0 THEN st
  ELSE LET t == Head(toks)
           rest == Tail(toks)
       IN IF ImplIsAsciiDigit(t)
          THEN ImplScanInt(loc, rest,
                 IntSt(st.ok, TRUE, st.ival * 10 + ImplDigitVal(t),
                       st.groupLen + 1, st.groups, st.kind, st.westOk, st.indianOk))
          ELSE IF ImplIsGroupTok(loc, t)
          THEN IF ~st.seen \/ st.groupLen = 0
               THEN IntFail(st)
               ELSE IF st.kind /= "" /\ st.kind /= t
                    THEN IntFail(st)
                    ELSE ImplScanInt(loc, rest,
                           IntSt(TRUE, TRUE, st.ival, 0, st.groups + 1,
                                 IF st.kind = "" THEN t ELSE st.kind,
                                 st.westOk /\ (IF st.groups = 0 THEN st.groupLen <= 3 ELSE st.groupLen = 3),
                                 st.indianOk /\ (IF st.groups = 0 THEN st.groupLen <= 2 ELSE st.groupLen = 2)))
          ELSE IntFail(st)

ImplBad == [reason |-> "Malformed", minor |-> 0]
ImplInexact == [reason |-> "Inexact", minor |-> 0]
ImplOk(m) == [reason |-> "Ok", minor |-> m]

ImplParse(loc, cur, raw) ==
  LET t1 == ImplTrim(raw)
      t2 == ImplStrip(t1, cur)
      n == ImplTrim(ImplNormSeq(t2))
      neg == Len(n) > 0 /\ n[1] = "-"
      pos == Len(n) > 0 /\ n[1] = "+"
      body == IF neg \/ pos THEN DropSeq(n, 1) ELSE n
      sep == ImplSep(loc)
  IN IF Len(body) = 0 THEN ImplBad
     ELSE LET sc == ImplCountToken(body, sep, 1)
              fp == ImplFirstTokenIndex(body, sep, 1)
              intToks == IF sc = 1 THEN TakeSeq(body, fp - 1) ELSE body
              fracToks == IF sc = 1 THEN DropSeq(body, fp) ELSE <<>>
          IN IF sc > 1 THEN ImplBad
             ELSE IF sc = 1 /\ Len(fracToks) = 0 THEN ImplBad
             ELSE LET st == ImplScanInt(loc, intToks,
                                IntSt(TRUE, FALSE, 0, 0, 0, "", TRUE, TRUE))
                      groupsOk == IF BadGroupingAccepted THEN TRUE
                                  ELSE IF st.groups = 0 THEN TRUE
                                  ELSE st.groupLen = 3
                                       /\ (st.westOk \/ (ImplIndian(loc) /\ st.indianOk))
                  IN IF ~st.ok \/ ~st.seen \/ ~groupsOk THEN ImplBad
                     ELSE IF ~ImplAllDigits(fracToks) THEN ImplBad
                     ELSE LET mu == ImplMinorUnits(cur)
                              fcnt == Len(fracToks)
                              fval == ImplDigitsAcc(fracToks, 0)
                          IN IF fcnt > mu
                             THEN LET extra == fcnt - mu
                                      p10 == ImplPow10(extra)
                                  IN IF fval % p10 = 0
                                     THEN LET mag == st.ival * ImplPow10(mu) + fval \div p10
                                          IN ImplOk(IF neg THEN -mag ELSE mag)
                                     ELSE IF SubMinorRounds
                                          THEN LET r == (fval + 5 * ImplPow10(extra - 1)) \div p10
                                                   mag == st.ival * ImplPow10(mu) + r
                                               IN ImplOk(IF neg THEN -mag ELSE mag)
                                          ELSE ImplInexact
                             ELSE LET mag == st.ival * ImplPow10(mu)
                                              + fval * ImplPow10(mu - fcnt)
                                  IN ImplOk(IF neg THEN -mag ELSE mag)

(* ---------------- independent oracle ------------------------------------- *)

OracleSep(loc) ==
  IF loc = "fr-FR" THEN "COMMA"
  ELSE IF loc = "de-CH" THEN "COMMA"
  ELSE "DOT"

OracleIndian(loc) ==
  IF loc = "hi-IN" THEN TRUE ELSE FALSE

OracleGroupOther(loc) ==
  IF OracleSep(loc) = "COMMA" THEN "DOT" ELSE "COMMA"

OracleGroupTokens(loc) ==
  {"SP", "NBSP", "NNBSP", "APOS", "RSQ", "ATHOU", OracleGroupOther(loc)}

OracleIsAsciiDigit(t) == t \in AsciiDigitSet
OracleIsGroupTok(loc, t) == t \in OracleGroupTokens(loc)

OracleDigitVal(t) == IdxOf(AsciiDigits, t) - 1

OracleNonAsciiVal(t) ==
  IF t \in ArDigitSet THEN IdxOf(ArDigits, t) - 1
  ELSE IF t \in FaDigitSet THEN IdxOf(FaDigits, t) - 1
  ELSE IF t \in DevDigitSet THEN IdxOf(DevDigits, t) - 1
  ELSE IdxOf(FwDigits, t) - 1

OracleNormToken(t) ==
  IF t \in AsciiDigitSet THEN t
  ELSE IF t \in NonAsciiDigitTokens THEN AsciiDigits[OracleNonAsciiVal(t) + 1]
  ELSE IF t = "ADEC" THEN "DOT"
  ELSE t

OracleMinorUnits(cur) ==
  IF cur = "EUR" THEN 2 ELSE 3

OracleCode(cur) ==
  IF cur = "EUR" THEN "EUR" ELSE "KWD"

OracleSymbol(cur) ==
  IF cur = "EUR" THEN "EURS" ELSE "KWDS"

OraclePow10(n) ==
  IF n = 0 THEN 1
  ELSE IF n = 1 THEN 10
  ELSE IF n = 2 THEN 100
  ELSE IF n = 3 THEN 1000
  ELSE IF n = 4 THEN 10000
  ELSE IF n = 5 THEN 100000
  ELSE IF n = 6 THEN 1000000
  ELSE IF n = 7 THEN 10000000
  ELSE IF n = 8 THEN 100000000
  ELSE 1

RECURSIVE OracleNormSeq(_)
OracleNormSeq(s) ==
  IF Len(s) = 0 THEN <<>>
  ELSE <<OracleNormToken(Head(s))>> \o OracleNormSeq(Tail(s))

RECURSIVE OracleTrimL(_, _)
OracleTrimL(s, i) ==
  IF i > Len(s) THEN i
  ELSE IF s[i] \in OracleTrimTokens THEN OracleTrimL(s, i + 1)
  ELSE i

RECURSIVE OracleTrimR(_, _)
OracleTrimR(s, i) ==
  IF i < 1 THEN i
  ELSE IF s[i] \in OracleTrimTokens THEN OracleTrimR(s, i - 1)
  ELSE i

OracleTrim(s) ==
  LET a == OracleTrimL(s, 1)
      b == OracleTrimR(s, Len(s))
  IN Slice(s, a, b)

OracleStripOne(s, cur) ==
  LET code == OracleCode(cur)
      sym == OracleSymbol(cur)
      n == Len(s)
  IN IF n > 1 /\ s[1] = code THEN DropSeq(s, 1)
     ELSE IF n > 1 /\ s[1] = sym THEN DropSeq(s, 1)
     ELSE IF n > 1 /\ s[n] = code THEN TakeSeq(s, n - 1)
     ELSE IF n > 1 /\ s[n] = sym THEN TakeSeq(s, n - 1)
     ELSE s

RECURSIVE OracleSepScan(_, _, _, _, _)
OracleSepScan(s, sep, i, cnt, first) ==
  IF i > Len(s) THEN [cnt |-> cnt, first |-> first]
  ELSE IF s[i] = sep THEN OracleSepScan(s, sep, i + 1, cnt + 1, IF cnt = 0 THEN i ELSE first)
  ELSE OracleSepScan(s, sep, i + 1, cnt, first)

RECURSIVE OracleAllKnownInt(_, _)
OracleAllKnownInt(loc, s) ==
  IF Len(s) = 0 THEN TRUE
  ELSE (OracleIsAsciiDigit(Head(s)) \/ OracleIsGroupTok(loc, Head(s)))
       /\ OracleAllKnownInt(loc, Tail(s))

RECURSIVE OracleSameKindsRec(_, _)
OracleSameKindsRec(s, kind) ==
  IF Len(s) = 0 THEN TRUE
  ELSE LET t == Head(s)
       IN IF OracleIsAsciiDigit(t) THEN OracleSameKindsRec(Tail(s), kind)
          ELSE IF kind = "" THEN OracleSameKindsRec(Tail(s), t)
          ELSE t = kind /\ OracleSameKindsRec(Tail(s), kind)

OracleSameKinds(s) == OracleSameKindsRec(s, "")

RECURSIVE OracleGroupLens(_, _, _)
OracleGroupLens(s, curLen, acc) ==
  IF Len(s) = 0 THEN Append(acc, curLen)
  ELSE IF OracleIsAsciiDigit(Head(s)) THEN OracleGroupLens(Tail(s), curLen + 1, acc)
  ELSE OracleGroupLens(Tail(s), 0, Append(acc, curLen))

OracleGroupLengths(s) == OracleGroupLens(s, 0, <<>>)

OracleLensValid(loc, lens) ==
  LET k == Len(lens)
      latinOk == k >= 2
                 /\ lens[1] >= 1
                 /\ lens[1] <= 3
                 /\ lens[k] = 3
                 /\ \A j \in 2..(k - 1) : lens[j] = 3
      indianOk == k >= 2
                  /\ lens[1] >= 1
                  /\ lens[1] <= 2
                  /\ lens[k] = 3
                  /\ \A j \in 2..(k - 1) : lens[j] = 2
  IN IF k = 0 THEN FALSE
     ELSE IF k = 1 THEN lens[1] >= 1
     ELSE latinOk \/ (OracleIndian(loc) /\ indianOk)

RECURSIVE OracleAllDigits(_)
OracleAllDigits(s) ==
  IF Len(s) = 0 THEN TRUE
  ELSE OracleIsAsciiDigit(Head(s)) /\ OracleAllDigits(Tail(s))

RECURSIVE OracleDigitVals(_)
OracleDigitVals(s) ==
  IF Len(s) = 0 THEN <<>>
  ELSE IF OracleIsAsciiDigit(Head(s))
       THEN <<OracleDigitVal(Head(s))>> \o OracleDigitVals(Tail(s))
       ELSE OracleDigitVals(Tail(s))

RECURSIVE OracleWeighted(_)
OracleWeighted(vals) ==
  IF Len(vals) = 0 THEN 0
  ELSE Head(vals) * OraclePow10(Len(vals) - 1) + OracleWeighted(Tail(vals))

OracleBad == [reason |-> "Malformed", minor |-> 0]
OracleInexact == [reason |-> "Inexact", minor |-> 0]

OracleAccepted(m) ==
  IF WrongOracle THEN [reason |-> "Ok", minor |-> m + 1]
  ELSE [reason |-> "Ok", minor |-> m]

OracleClassify(loc, cur, raw) ==
  LET t1 == OracleTrim(raw)
      t2 == OracleStripOne(t1, cur)
      n == OracleNormSeq(OracleTrim(t2))
      neg == Len(n) > 0 /\ n[1] = "-"
      pos == Len(n) > 0 /\ n[1] = "+"
      body == IF neg \/ pos THEN DropSeq(n, 1) ELSE n
  IN IF Len(n) = 0 THEN OracleBad
     ELSE IF Len(body) = 0 THEN OracleBad
     ELSE LET sep == OracleSep(loc)
              info == OracleSepScan(body, sep, 1, 0, 0)
          IN IF info.cnt > 1 THEN OracleBad
             ELSE LET intToks == IF info.cnt = 1 THEN TakeSeq(body, info.first - 1) ELSE body
                      fracToks == IF info.cnt = 1 THEN DropSeq(body, info.first) ELSE <<>>
                      known == OracleAllKnownInt(loc, intToks)
                      kinds == OracleSameKinds(intToks)
                      lens == OracleGroupLengths(intToks)
                      lensOk == OracleLensValid(loc, lens)
                      ivals == OracleDigitVals(intToks)
                      fracOk == IF info.cnt = 1
                                THEN Len(fracToks) > 0 /\ OracleAllDigits(fracToks)
                                ELSE TRUE
                      fvals == OracleDigitVals(fracToks)
                  IN IF ~known \/ ~kinds \/ ~lensOk \/ ~fracOk \/ Len(ivals) = 0
                     THEN OracleBad
                     ELSE LET intVal == OracleWeighted(ivals)
                              fcnt == Len(fvals)
                              fracVal == OracleWeighted(fvals)
                              mu == OracleMinorUnits(cur)
                          IN IF fcnt > mu
                             THEN LET extra == fcnt - mu
                                      nonzero == \E j \in (mu + 1)..fcnt : fvals[j] /= 0
                                  IN IF nonzero THEN OracleInexact
                                     ELSE LET mag == intVal * OraclePow10(mu)
                                                        + fracVal \div OraclePow10(extra)
                                          IN OracleAccepted(IF neg THEN -mag ELSE mag)
                             ELSE LET mag == intVal * OraclePow10(mu)
                                                + fracVal * OraclePow10(mu - fcnt)
                                  IN OracleAccepted(IF neg THEN -mag ELSE mag)

(* ---------------- finite input catalogue --------------------------------- *)

Mk(toks, tag) == [toks |-> toks, tag |-> tag, ascii |-> toks]
MkA(toks, tag, ascii) == [toks |-> toks, tag |-> tag, ascii |-> ascii]

Inputs == <<
  (* plain and grouped Latin forms *)
  Mk(<<"1","2","3","4","DOT","5","6">>, "Good"),
  Mk(<<"1","COMMA","2","3","4","DOT","5","6">>, "Good"),
  Mk(<<"1","COMMA","2","3","4","COMMA","5","6","7","DOT","8","9">>, "Good"),
  Mk(<<"1","2","3","4","COMMA","5","6">>, "Good"),
  Mk(<<"1","SP","2","3","4","COMMA","5","6">>, "Good"),
  Mk(<<"1","NBSP","2","3","4","COMMA","5","6">>, "Good"),
  Mk(<<"1","NNBSP","2","3","4","COMMA","5","6">>, "Good"),
  Mk(<<"1","DOT","2","3","4","COMMA","5","6">>, "Good"),
  Mk(<<"1","APOS","2","3","4","COMMA","5","6">>, "Good"),
  Mk(<<"1","RSQ","2","3","4","COMMA","5","6">>, "Good"),
  (* Indian grouping *)
  Mk(<<"1","2","COMMA","3","4","COMMA","5","6","7","DOT","8","9">>, "Good"),
  Mk(<<"1","COMMA","2","3","COMMA","4","5","6","DOT","7","8">>, "Good"),
  (* signs, padding, widths *)
  Mk(<<"-","1","COMMA","2","3","4","DOT","5","6">>, "Good"),
  Mk(<<"+","1","COMMA","2","3","4","DOT","5","6">>, "Good"),
  Mk(<<"1","2","3","4">>, "Good"),
  Mk(<<"0","DOT","0","5">>, "Good"),
  Mk(<<"1","COMMA","2","3","4","DOT","5","6","0">>, "Good"),
  Mk(<<"0","0","1","COMMA","2","3","4","DOT","5","6">>, "Good"),
  Mk(<<"1","2","3","4","DOT","5","6","7">>, "Good"),
  Mk(<<"1","COMMA","2","3","4","DOT","5","6","7">>, "Good"),
  Mk(<<"0","COMMA","0","0","5">>, "Good"),
  Mk(<<"1","2","3","4","DOT","5","6","7","8">>, "Good"),
  Mk(<<"1","COMMA","2","3","4","DOT","5","6","7","8">>, "Good"),
  Mk(<<"SP","1","COMMA","2","3","4","DOT","5","6","SP">>, "Good"),
  Mk(<<"SP","SP","1","COMMA","2","3","4","DOT","5","6","SP","SP">>, "Good"),
  (* one leading or trailing own-currency marker *)
  Mk(<<"EUR","1","COMMA","2","3","4","DOT","5","6">>, "Marker"),
  Mk(<<"EUR","SP","1","COMMA","2","3","4","DOT","5","6">>, "Marker"),
  Mk(<<"1","COMMA","2","3","4","DOT","5","6","SP","EUR">>, "Marker"),
  Mk(<<"EURS","1","COMMA","2","3","4","DOT","5","6">>, "Marker"),
  Mk(<<"EURS","SP","1","COMMA","2","3","4","DOT","5","6">>, "Marker"),
  Mk(<<"1","COMMA","2","3","4","DOT","5","6","SP","EURS">>, "Marker"),
  Mk(<<"1","NBSP","2","3","4","COMMA","5","6","NBSP","EUR">>, "Marker"),
  Mk(<<"1","NNBSP","2","3","4","COMMA","5","6","NBSP","EUR">>, "Marker"),
  Mk(<<"EUR","-","1","COMMA","2","3","4","DOT","5","6">>, "Marker"),
  Mk(<<"EURS","-","1","COMMA","2","3","4","DOT","5","6">>, "Marker"),
  (* foreign markers *)
  Mk(<<"USD","1","COMMA","2","3","4","DOT","5","6">>, "Foreign"),
  Mk(<<"USD","1","DOT","0","0">>, "Foreign"),
  Mk(<<"US$","1","COMMA","2","3","4","DOT","5","6">>, "Foreign"),
  Mk(<<"1","COMMA","2","3","4","DOT","5","6","SP","USD">>, "Foreign"),
  Mk(<<"GBP","1","DOT","0","0">>, "Foreign"),
  Mk(<<"1","DOT","0","0","SP","US$">>, "Foreign"),
  (* repeated markers *)
  Mk(<<"EUR","SP","1","COMMA","2","3","4","DOT","5","6","SP","EUR">>, "Repeat"),
  Mk(<<"EURS","1","COMMA","2","3","4","DOT","5","6","SP","EUR">>, "Repeat"),
  Mk(<<"EUR","1","COMMA","2","3","4","DOT","5","6","SP","EURS">>, "Repeat"),
  Mk(<<"EURS","EURS","1","COMMA","2","3","4","DOT","5","6">>, "Repeat"),
  Mk(<<"EUR","SP","EUR","SP","1","DOT","0","0">>, "Repeat"),
  (* empty, sign-only and garbage *)
  Mk(<<>>, "Empty"),
  Mk(<<"SP">>, "Empty"),
  Mk(<<"-">>, "Empty"),
  Mk(<<"+">>, "Empty"),
  Mk(<<"abc">>, "Empty"),
  Mk(<<"EUR">>, "Empty"),
  Mk(<<"EURS">>, "Empty"),
  Mk(<<"EUR","SP","SP">>, "Empty"),
  Mk(<<"+","+","1">>, "Empty"),
  (* malformed grouping and repeated decimal separators *)
  Mk(<<"1","COMMA","2","3","4","5","DOT","0","0">>, "BadGroup"),
  Mk(<<"1","DOT","2","DOT","3">>, "BadGroup"),
  Mk(<<"1","COMMA","2","3","4","DOT","5","COMMA","6">>, "BadGroup"),
  Mk(<<"1","SP","2","3","4","COMMA","5","SP","6">>, "BadGroup"),
  Mk(<<"1","NBSP","2","3","4","SP","5","6","7","COMMA","8","9">>, "BadGroup"),
  Mk(<<"1","SP","2","3","4","APOS","5","6","7","COMMA","8","9">>, "BadGroup"),
  Mk(<<"1","DOT","2","3","4","5","COMMA","0","0">>, "BadGroup"),
  Mk(<<"1","2","COMMA","3","4","COMMA","4","5","6","7","DOT","8","9">>, "BadGroup"),
  Mk(<<"1","COMMA","2","3","4","COMMA","5","6","DOT","7","8">>, "BadGroup"),
  Mk(<<"COMMA","5","6">>, "BadGroup"),
  Mk(<<"DOT","5","6">>, "BadGroup"),
  Mk(<<"1","COMMA","2","3","4","DOT","5","6","DOT">>, "BadGroup"),
  Mk(<<"1","DOT","2","3","4","5","DOT","0","0">>, "BadGroup"),
  (* non-Latin digits with their ASCII mirror *)
  MkA(<<"ar1","ATHOU","ar2","ar3","ar4","ADEC","ar5","ar6">>, "NonLatin",
      <<"1","COMMA","2","3","4","DOT","5","6">>),
  MkA(<<"ar1","ar2","ar3","ar4","ADEC","ar5","ar6">>, "NonLatin",
      <<"1","2","3","4","DOT","5","6">>),
  MkA(<<"fa1","ATHOU","fa2","fa3","fa4","ADEC","fa5","fa6">>, "NonLatin",
      <<"1","COMMA","2","3","4","DOT","5","6">>),
  MkA(<<"fa1","fa2","fa3","fa4","DOT","fa5","fa6">>, "NonLatin",
      <<"1","2","3","4","DOT","5","6">>),
  MkA(<<"dev1","dev2","COMMA","dev3","dev4","COMMA","dev5","dev6","dev7","DOT","dev8","dev9">>, "NonLatin",
      <<"1","2","COMMA","3","4","COMMA","5","6","7","DOT","8","9">>),
  MkA(<<"dev1","dev2","dev3","dev4","DOT","dev5","dev6">>, "NonLatin",
      <<"1","2","3","4","DOT","5","6">>),
  MkA(<<"fw1","fw2","fw3","fw4","DOT","fw5","fw6">>, "NonLatin",
      <<"1","2","3","4","DOT","5","6">>)
>>

NL == Len(Locales)
NC == Len(Currencies)
NI == Len(Inputs)
TotalStates == NL * NC * NI

(* ---------------- state sweep -------------------------------------------- *)

VARIABLES
  idx,
  li,
  ci,
  ii,
  parsedReason,
  parsedMinor,
  oracleReason,
  oracleMinor

vars == <<idx, li, ci, ii, parsedReason, parsedMinor, oracleReason, oracleMinor>>

Init ==
  LET loc == Locales[1]
      cur == Currencies[1]
      inp == Inputs[1]
      p == ImplParse(loc, cur, inp.toks)
      q == OracleClassify(loc, cur, inp.toks)
  IN /\ idx = 0
     /\ li = 0
     /\ ci = 0
     /\ ii = 0
     /\ parsedReason = p.reason
     /\ parsedMinor = p.minor
     /\ oracleReason = q.reason
     /\ oracleMinor = q.minor

Next ==
  LET nxt == (idx + 1) % TotalStates
      nli == nxt % NL
      nci == (nxt \div NL) % NC
      nii == nxt \div (NL * NC)
      loc == Locales[nli + 1]
      cur == Currencies[nci + 1]
      inp == Inputs[nii + 1]
      p == ImplParse(loc, cur, inp.toks)
      q == OracleClassify(loc, cur, inp.toks)
  IN /\ idx' = nxt
     /\ li' = nli
     /\ ci' = nci
     /\ ii' = nii
     /\ parsedReason' = p.reason
     /\ parsedMinor' = p.minor
     /\ oracleReason' = q.reason
     /\ oracleMinor' = q.minor

Spec == Init /\ [][Next]_vars

(* ---------------- invariants --------------------------------------------- *)

CurLoc == Locales[li + 1]
CurCur == Currencies[ci + 1]
CurInp == Inputs[ii + 1]

TypeOk ==
  /\ idx \in 0..(TotalStates - 1)
  /\ li \in 0..(NL - 1)
  /\ ci \in 0..(NC - 1)
  /\ ii \in 0..(NI - 1)
  /\ parsedReason \in {"Ok", "Malformed", "Inexact"}
  /\ oracleReason \in {"Ok", "Malformed", "Inexact"}
  /\ parsedMinor \in -2000000000..2000000000
  /\ oracleMinor \in -2000000000..2000000000

OracleAgreement ==
  /\ parsedReason = oracleReason
  /\ (parsedReason = "Ok" => parsedMinor = oracleMinor)
  /\ (parsedReason /= "Ok" => parsedMinor = 0)

AcceptedValuesExact ==
  parsedReason = "Ok" =>
    parsedMinor = OracleClassify(CurLoc, CurCur, CurInp.toks).minor

DigitsNormalized ==
  LET res == OracleClassify(CurLoc, CurCur, CurInp.ascii)
  IN /\ parsedReason = res.reason
     /\ (parsedReason = "Ok" => parsedMinor = res.minor)

BadGroupingRejected ==
  CurInp.tag = "BadGroup" => parsedReason = "Malformed"

ForeignMarkerRejected ==
  CurInp.tag = "Foreign" => parsedReason = "Malformed"

RepeatedMarkerRejected ==
  CurInp.tag = "Repeat" => parsedReason = "Malformed"

EmptyRejected ==
  CurInp.tag = "Empty" => parsedReason = "Malformed"

InexactOnExtraDigits ==
  oracleReason = "Inexact" => parsedReason = "Inexact"

MarkerStripped ==
  CurInp.tag = "Marker" =>
    LET res == OracleClassify(CurLoc, CurCur,
                    OracleStripOne(OracleTrim(CurInp.toks), CurCur))
    IN /\ parsedReason = res.reason
       /\ (parsedReason = "Ok" => parsedMinor = res.minor)

MarkerForeignRejected ==
  CurInp.tag = "Marker" /\ CurCur /= "EUR" => parsedReason = "Malformed"

Inv ==
  /\ TypeOk
  /\ OracleAgreement
  /\ AcceptedValuesExact
  /\ DigitsNormalized
  /\ BadGroupingRejected
  /\ ForeignMarkerRejected
  /\ RepeatedMarkerRejected
  /\ EmptyRejected
  /\ InexactOnExtraDigits
  /\ MarkerStripped
  /\ MarkerForeignRejected
=============================================================================
