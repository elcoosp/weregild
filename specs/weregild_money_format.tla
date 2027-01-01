----------------------- MODULE weregild_money_format -----------------------
(*
  Protocol-level TLA+ model of weregild locale money formatting (WER-21).

  Modelled from weregild/format.blood (format_money and format_money_fallback)
  and weregild/money.blood (Money.format):

    - finite locale tags: the bundled tags en, fr, de, ar, ja, hi and ru, three
      well-formed but unbundled tags (en-US, en-GB, xx-YY) that glotte formats
      through its root style, and nine unparseable tags ("", "  ", "!!",
      "en_US", "en--US", "123", "not a locale!", "de_DE", LONG);
    - finite currencies: JPY (0 minor units), EUR (2 minor units), KWD (3);
    - finite amounts: 0, 5, -5, 1234, -1234, 123456, -123456 and the large
      EUR-scale amount 123456789;
    - the implementation model mirrors format_money: an unparseable tag calls
      format_money_fallback = Money.format ("CODE" SP sign digits [DOT frac]
      with no grouping and exactly the currency's minor-unit fraction digits);
      a parseable tag renders through the locale style (Latin or Indian
      grouping, locale group and decimal separators, ASCII or Arabic-Indic
      digits, currency code prefix or NBSP-suffixed, Arabic RLM/ALM head) with
      exactly the currency's minor-unit fraction digits and no rounding;
    - the independent oracle never calls an implementation predicate: it
      derives the style from its own table, extracts integer digits by
      positional weights, groups by right-to-left chunking, computes the
      fraction from explicit positional division, and builds the fallback from
      its own currency table. The WrongOracle flag appends a marker token so
      the mutant-oracle-non-identity config proves the oracle is not an
      identity copy of the implementation.

  Main config checks:
    TypeOk             : state domains and bounds
    OracleAgreement    : the implementation output equals the oracle output
    NoRounding         : a valid locale output re-parses to the exact input
                         minor amount (never a rounded or truncated value)
    MinorDigitsExact   : a valid locale output carries exactly the currency's
                         minor-unit fraction digits (0 for JPY, 2 for EUR,
                         3 for KWD)
    GroupingPlacement  : the rendered output has one decimal separator when
                         mu > 0 and none when mu = 0, exactly mu fraction
                         digits, and well-formed Latin or Indian groups
    Deterministic      : two renders of the same state are identical
    FallbackOnInvalid  : an unparseable tag renders the canonical Money.format
                         string
    CurrencySymbol     : a valid locale output carries the currency's code
    Inv                : conjunction of the above

  Mutants flip one flag at a time and must fail:
    WrongDigits         : rendered digits are shifted by one
    BadGrouping         : grouping inserts separators every two digits
    NoFallback          : an unparseable tag renders through the root style
    RoundingFormat      : the glotte path rounds the amount to whole units
    WrongCurrencySymbol : the currency code is rendered as "USD"
    WrongOracle         : the independent oracle appends a marker token
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  WrongDigits,
  BadGrouping,
  NoFallback,
  RoundingFormat,
  WrongCurrencySymbol,
  WrongOracle

(* ---------------- finite tables ------------------------------------------ *)

AsciiDigits == <<"0", "1", "2", "3", "4", "5", "6", "7", "8", "9">>
ArDigits == <<"ar0", "ar1", "ar2", "ar3", "ar4", "ar5", "ar6", "ar7", "ar8", "ar9">>

AsciiDigitSet == {AsciiDigits[i] : i \in 1..10}
ArDigitSet == {ArDigits[i] : i \in 1..10}

ValidTags == <<"en", "fr", "de", "ar", "ja", "hi", "ru", "en-US", "en-GB", "xx-YY">>
InvalidTags == <<"", "  ", "!!", "en_US", "en--US", "123", "not a locale!", "de_DE", "LONG">>
AllTags == ValidTags \o InvalidTags

ValidTagSet == {"en", "fr", "de", "ar", "ja", "hi", "ru", "en-US", "en-GB", "xx-YY"}
OracleValidSet == {"en", "en-US", "en-GB", "xx-YY", "ja", "hi", "fr", "de", "ru", "ar"}

Currencies == <<"JPY", "EUR", "KWD">>

Amounts == <<0, 5, -5, 1234, -1234, 123456, -123456, 123456789>>

Tokens == AsciiDigitSet \cup ArDigitSet \cup
          {"SP", "NBSP", "NNBSP", "RLM", "ALM", "-", ",", ".", "ATHOU", "ADEC",
           "EUR", "JPY", "KWD", "USD", "X"}

IdxOf(seq, t) == CHOOSE i \in 1..Len(seq) : seq[i] = t

(* ---------------- shared sequence helpers -------------------------------- *)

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

RECURSIVE CountTok(_, _)
CountTok(s, tok) ==
  IF Len(s) = 0 THEN 0
  ELSE (IF Head(s) = tok THEN 1 ELSE 0) + CountTok(Tail(s), tok)

RECURSIVE FirstTokIndex(_, _, _)
FirstTokIndex(s, tok, i) ==
  IF i > Len(s) THEN 0
  ELSE IF s[i] = tok THEN i
  ELSE FirstTokIndex(s, tok, i + 1)

RECURSIVE TokensContain(_, _)
TokensContain(s, tok) ==
  IF Len(s) = 0 THEN FALSE
  ELSE IF Head(s) = tok THEN TRUE
  ELSE TokensContain(Tail(s), tok)

RECURSIVE Pow10(_)
Pow10(n) == IF n <= 0 THEN 1 ELSE 10 * Pow10(n - 1)

(* ---------------- implementation ----------------------------------------- *)

ImplValid(tag) == tag \in ValidTagSet

ImpMinorUnits(cur) ==
  IF cur = "JPY" THEN 0
  ELSE IF cur = "EUR" THEN 2
  ELSE 3

ImpCode(cur) ==
  IF WrongCurrencySymbol THEN "USD"
  ELSE IF cur = "JPY" THEN "JPY"
  ELSE IF cur = "EUR" THEN "EUR"
  ELSE "KWD"

ImpStyle(tag) ==
  IF tag = "fr" THEN
    [grp |-> "LATIN", gsep |-> "NNBSP", dsep |-> ",", scr |-> "ASCII",
     suf |-> TRUE, pos |-> <<>>, neg |-> <<"-">>]
  ELSE IF tag = "de" THEN
    [grp |-> "LATIN", gsep |-> ".", dsep |-> ",", scr |-> "ASCII",
     suf |-> TRUE, pos |-> <<>>, neg |-> <<"-">>]
  ELSE IF tag = "ru" THEN
    [grp |-> "LATIN", gsep |-> "NBSP", dsep |-> ",", scr |-> "ASCII",
     suf |-> TRUE, pos |-> <<>>, neg |-> <<"-">>]
  ELSE IF tag = "ar" THEN
    [grp |-> "LATIN", gsep |-> "ATHOU", dsep |-> "ADEC", scr |-> "ARABIC",
     suf |-> TRUE, pos |-> <<"RLM">>, neg |-> <<"ALM", "-", "RLM">>]
  ELSE IF tag = "hi" THEN
    [grp |-> "INDIAN", gsep |-> ",", dsep |-> ".", scr |-> "ASCII",
     suf |-> FALSE, pos |-> <<>>, neg |-> <<"-">>]
  ELSE
    [grp |-> "LATIN", gsep |-> ",", dsep |-> ".", scr |-> "ASCII",
     suf |-> FALSE, pos |-> <<>>, neg |-> <<"-">>]

RECURSIVE ImpDigitsRec(_, _)
ImpDigitsRec(n, acc) ==
  IF n = 0 THEN IF Len(acc) = 0 THEN <<"0">> ELSE acc
  ELSE ImpDigitsRec(n \div 10, <<AsciiDigits[(n % 10) + 1]>> \o acc)

ImpAsciiDigitsOf(n) == ImpDigitsRec(n, <<>>)

RECURSIVE ImpPadLeft(_, _)
ImpPadLeft(toks, mu) ==
  IF Len(toks) >= mu THEN toks
  ELSE ImpPadLeft(<<"0">> \o toks, mu)

ImpDigitTok(d, script) ==
  LET dd == IF WrongDigits THEN (d + 1) % 10 ELSE d
  IN IF script = "ARABIC" THEN ArDigits[dd + 1] ELSE AsciiDigits[dd + 1]

RECURSIVE ImpMapScript(_, _)
ImpMapScript(toks, script) ==
  IF Len(toks) = 0 THEN <<>>
  ELSE IF script = "ASCII" /\ ~WrongDigits THEN toks
  ELSE <<ImpDigitTok(IdxOf(AsciiDigits, Head(toks)) - 1, script)>>
       \o ImpMapScript(Tail(toks), script)

ImpEffMag(amt, mu) ==
  LET mag == IF amt < 0 THEN -amt ELSE amt
      p == Pow10(mu)
      q == mag \div p
      r == mag % p
  IN IF RoundingFormat /\ mu > 0
     THEN IF 2 * r >= p THEN (q + 1) * p ELSE q * p
     ELSE mag

RECURSIVE ImpGroupLatin(_, _, _)
ImpGroupLatin(toks, sep, i) ==
  IF i > Len(toks) THEN <<>>
  ELSE LET rem == Len(toks) - i + 1
           needSep == i > 1 /\ (rem % 3 = 0)
       IN (IF needSep THEN <<sep>> ELSE <<>>) \o <<toks[i]>>
          \o ImpGroupLatin(toks, sep, i + 1)

RECURSIVE ImpGroupIndian(_, _, _)
ImpGroupIndian(toks, sep, i) ==
  IF i > Len(toks) THEN <<>>
  ELSE LET rem == Len(toks) - i + 1
           needSep == i > 1 /\ (rem = 3 \/ (rem > 3 /\ rem % 2 = 1))
       IN (IF needSep THEN <<sep>> ELSE <<>>) \o <<toks[i]>>
          \o ImpGroupIndian(toks, sep, i + 1)

RECURSIVE ImpGroupBad(_, _, _)
ImpGroupBad(toks, sep, i) ==
  IF i > Len(toks) THEN <<>>
  ELSE LET rem == Len(toks) - i + 1
           needSep == i > 1 /\ (rem % 2 = 0)
       IN (IF needSep THEN <<sep>> ELSE <<>>) \o <<toks[i]>>
          \o ImpGroupBad(toks, sep, i + 1)

ImpGroup(toks, st) ==
  IF BadGrouping THEN ImpGroupBad(toks, st.gsep, 1)
  ELSE IF st.grp = "INDIAN" THEN ImpGroupIndian(toks, st.gsep, 1)
  ELSE ImpGroupLatin(toks, st.gsep, 1)

ImpFormatStyle(st, cur, amt) ==
  LET mu == ImpMinorUnits(cur)
      mag == ImpEffMag(amt, mu)
      p == Pow10(mu)
      intPart == mag \div p
      fracPart == mag % p
      intToks == ImpMapScript(ImpAsciiDigitsOf(intPart), st.scr)
      grouped == ImpGroup(intToks, st)
      fracToks == IF mu = 0 THEN <<>>
                  ELSE ImpMapScript(ImpPadLeft(ImpAsciiDigitsOf(fracPart), mu), st.scr)
      body == grouped \o (IF mu = 0 THEN <<>> ELSE <<st.dsep>> \o fracToks)
      head == IF amt < 0 THEN st.neg ELSE st.pos
      code == ImpCode(cur)
  IN head \o (IF st.suf THEN body \o <<"NBSP">> \o <<code>>
              ELSE <<code>> \o body)

ImpFallback(cur, amt) ==
  LET mu == ImpMinorUnits(cur)
      mag == IF amt < 0 THEN -amt ELSE amt
      p == Pow10(mu)
      intToks == ImpAsciiDigitsOf(mag \div p)
      fracToks == IF mu = 0 THEN <<>>
                  ELSE ImpPadLeft(ImpAsciiDigitsOf(mag % p), mu)
      body == intToks \o (IF mu = 0 THEN <<>> ELSE <<".">> \o fracToks)
      sign == IF amt < 0 THEN <<"-">> ELSE <<>>
  IN <<ImpCode(cur), "SP">> \o sign \o body

ImpFormat(tag, cur, amt) ==
  IF ~ImplValid(tag)
  THEN IF NoFallback THEN ImpFormatStyle(ImpStyle("en"), cur, amt)
       ELSE ImpFallback(cur, amt)
  ELSE ImpFormatStyle(ImpStyle(tag), cur, amt)

(* ---------------- independent oracle ------------------------------------- *)

OracleValid(tag) == tag \in OracleValidSet

OracleMinorUnits(cur) ==
  IF cur = "JPY" THEN 0
  ELSE IF cur = "KWD" THEN 3
  ELSE 2

OracleCode(cur) ==
  IF cur = "JPY" THEN "JPY"
  ELSE IF cur = "EUR" THEN "EUR"
  ELSE "KWD"

OracleStyle(tag) ==
  IF tag = "fr" THEN
    [kind |-> "LATIN", sep |-> "NNBSP", dec |-> ",", script |-> "ASCII",
     suffix |-> TRUE, pos |-> <<>>, neg |-> <<"-">>]
  ELSE IF tag = "de" THEN
    [kind |-> "LATIN", sep |-> ".", dec |-> ",", script |-> "ASCII",
     suffix |-> TRUE, pos |-> <<>>, neg |-> <<"-">>]
  ELSE IF tag = "ru" THEN
    [kind |-> "LATIN", sep |-> "NBSP", dec |-> ",", script |-> "ASCII",
     suffix |-> TRUE, pos |-> <<>>, neg |-> <<"-">>]
  ELSE IF tag = "ar" THEN
    [kind |-> "LATIN", sep |-> "ATHOU", dec |-> "ADEC", script |-> "ARABIC",
     suffix |-> TRUE, pos |-> <<"RLM">>, neg |-> <<"ALM", "-", "RLM">>]
  ELSE IF tag = "hi" THEN
    [kind |-> "INDIAN", sep |-> ",", dec |-> ".", script |-> "ASCII",
     suffix |-> FALSE, pos |-> <<>>, neg |-> <<"-">>]
  ELSE
    [kind |-> "LATIN", sep |-> ",", dec |-> ".", script |-> "ASCII",
     suffix |-> FALSE, pos |-> <<>>, neg |-> <<"-">>]

RECURSIVE OracleDigitCount(_)
OracleDigitCount(n) == IF n < 10 THEN 1 ELSE 1 + OracleDigitCount(n \div 10)

OracleDigitAt(n, total, pos) == (n \div Pow10(total - 1 - pos)) % 10

RECURSIVE OracleAsciiDigits(_, _, _)
OracleAsciiDigits(n, total, pos) ==
  IF pos >= total THEN <<>>
  ELSE <<AsciiDigits[OracleDigitAt(n, total, pos) + 1]>>
       \o OracleAsciiDigits(n, total, pos + 1)

OracleAsciiOf(n) == OracleAsciiDigits(n, OracleDigitCount(n), 0)

OracleFracDigits(frac, mu) ==
  IF mu = 0 THEN <<>>
  ELSE [j \in 1..mu |-> AsciiDigits[((frac \div Pow10(mu - j)) % 10) + 1]]

OracleMapScript(toks, script) ==
  IF script = "ASCII" THEN toks
  ELSE [j \in 1..Len(toks) |-> ArDigits[IdxOf(AsciiDigits, toks[j])]]

RECURSIVE OracleLatinChunks(_, _)
OracleLatinChunks(toks, sep) ==
  IF Len(toks) <= 3 THEN toks
  ELSE LET k == Len(toks) - 3
       IN OracleLatinChunks(TakeSeq(toks, k), sep) \o <<sep>> \o DropSeq(toks, k)

RECURSIVE OracleIndianHead(_, _)
OracleIndianHead(toks, sep) ==
  IF Len(toks) <= 2 THEN toks
  ELSE LET k == Len(toks) - 2
       IN OracleIndianHead(TakeSeq(toks, k), sep) \o <<sep>> \o DropSeq(toks, k)

RECURSIVE OracleIndianChunks(_, _)
OracleIndianChunks(toks, sep) ==
  IF Len(toks) <= 3 THEN toks
  ELSE LET k == Len(toks) - 3
       IN OracleIndianHead(TakeSeq(toks, k), sep) \o <<sep>> \o DropSeq(toks, k)

OracleGroup(toks, st) ==
  IF st.kind = "INDIAN" THEN OracleIndianChunks(toks, st.sep)
  ELSE OracleLatinChunks(toks, st.sep)

OracleFormatStyle(st, cur, amt) ==
  LET mu == OracleMinorUnits(cur)
      mag == IF amt < 0 THEN -amt ELSE amt
      p == Pow10(mu)
      intPart == mag \div p
      fracPart == mag % p
      intToks == OracleMapScript(OracleAsciiOf(intPart), st.script)
      grouped == OracleGroup(intToks, st)
      fracToks == OracleMapScript(OracleFracDigits(fracPart, mu), st.script)
      body == grouped \o (IF mu = 0 THEN <<>> ELSE <<st.dec>> \o fracToks)
      head == IF amt < 0 THEN st.neg ELSE st.pos
      code == OracleCode(cur)
  IN head \o (IF st.suffix THEN body \o <<"NBSP">> \o <<code>>
              ELSE <<code>> \o body)

OracleFallback(cur, amt) ==
  LET mu == OracleMinorUnits(cur)
      mag == IF amt < 0 THEN -amt ELSE amt
      p == Pow10(mu)
      body == OracleAsciiOf(mag \div p)
              \o (IF mu = 0 THEN <<>> ELSE <<".">> \o OracleFracDigits(mag % p, mu))
      sign == IF amt < 0 THEN <<"-">> ELSE <<>>
  IN <<OracleCode(cur), "SP">> \o sign \o body

OracleRaw(tag, cur, amt) ==
  IF OracleValid(tag) THEN OracleFormatStyle(OracleStyle(tag), cur, amt)
  ELSE OracleFallback(cur, amt)

OracleFormat(tag, cur, amt) ==
  IF WrongOracle THEN OracleRaw(tag, cur, amt) \o <<"X">>
  ELSE OracleRaw(tag, cur, amt)

(* ---------------- re-parse of a rendered output --------------------------- *)

ParseNumBody(tag, cur, toks) ==
  LET st == ImpStyle(tag)
      n0 == Len(toks)
      s1 == IF st.scr = "ARABIC" /\ n0 >= 2 /\ toks[1] = "ALM" /\ toks[2] = "-"
            THEN DropSeq(toks, 2)
            ELSE IF n0 >= 1 /\ toks[1] = "-" THEN DropSeq(toks, 1)
            ELSE toks
      neg == s1 /= toks
      s2 == IF Len(s1) >= 1 /\ Head(s1) = "RLM" THEN DropSeq(s1, 1) ELSE s1
      m == Len(s2)
      codeOk == IF st.suf
                THEN m >= 1 /\ s2[m] = OracleCode(cur)
                ELSE m >= 1 /\ s2[1] = OracleCode(cur)
      s3 == IF ~codeOk THEN s2
            ELSE IF st.suf
                 THEN IF m >= 2 /\ s2[m - 1] = "NBSP" THEN TakeSeq(s2, m - 2)
                      ELSE TakeSeq(s2, m - 1)
                 ELSE DropSeq(s2, 1)
  IN [neg |-> neg, ok |-> codeOk, body |-> s3]

RECURSIVE ScanDigits(_, _, _)
ScanDigits(toks, script, acc) ==
  IF Len(toks) = 0 THEN [ok |-> TRUE, val |-> acc]
  ELSE LET t == Head(toks)
           isDig == IF script = "ARABIC" THEN t \in ArDigitSet ELSE t \in AsciiDigitSet
           d == IF script = "ARABIC" THEN IdxOf(ArDigits, t) - 1
                ELSE IdxOf(AsciiDigits, t) - 1
       IN IF isDig THEN ScanDigits(Tail(toks), script, acc * 10 + d)
          ELSE [ok |-> FALSE, val |-> acc]

RECURSIVE ScanInt(_, _, _, _)
ScanInt(toks, script, gsep, acc) ==
  IF Len(toks) = 0 THEN [ok |-> TRUE, val |-> acc]
  ELSE LET t == Head(toks)
           isDig == IF script = "ARABIC" THEN t \in ArDigitSet ELSE t \in AsciiDigitSet
           d == IF script = "ARABIC" THEN IdxOf(ArDigits, t) - 1
                ELSE IdxOf(AsciiDigits, t) - 1
       IN IF t = gsep THEN ScanInt(Tail(toks), script, gsep, acc)
          ELSE IF isDig THEN ScanInt(Tail(toks), script, gsep, acc * 10 + d)
          ELSE [ok |-> FALSE, val |-> acc]

ParseRendered(tag, cur, toks) ==
  IF ~ImplValid(tag) THEN [ok |-> FALSE, minor |-> 0, fracCount |-> 0]
  ELSE LET nb == ParseNumBody(tag, cur, toks)
           st == ImpStyle(tag)
           mu == ImpMinorUnits(cur)
           body == nb.body
           dcnt == CountTok(body, st.dsep)
           fp == FirstTokIndex(body, st.dsep, 1)
       IN IF ~nb.ok THEN [ok |-> FALSE, minor |-> 0, fracCount |-> 0]
          ELSE IF mu = 0
               THEN IF dcnt /= 0 THEN [ok |-> FALSE, minor |-> 0, fracCount |-> 0]
                    ELSE LET sc == ScanInt(body, st.scr, st.gsep, 0)
                         IN IF sc.ok
                            THEN [ok |-> TRUE,
                                  minor |-> (IF nb.neg THEN -sc.val ELSE sc.val),
                                  fracCount |-> 0]
                            ELSE [ok |-> FALSE, minor |-> 0, fracCount |-> 0]
               ELSE IF dcnt /= 1 THEN [ok |-> FALSE, minor |-> 0, fracCount |-> 0]
                    ELSE LET intToks == TakeSeq(body, fp - 1)
                             fracToks == DropSeq(body, fp)
                             sc == ScanInt(intToks, st.scr, st.gsep, 0)
                             fs == ScanDigits(fracToks, st.scr, 0)
                             fc == Len(fracToks)
                         IN IF sc.ok /\ fs.ok /\ fc = mu
                            THEN LET mag == sc.val * Pow10(mu) + fs.val
                                 IN [ok |-> TRUE,
                                     minor |-> (IF nb.neg THEN -mag ELSE mag),
                                     fracCount |-> fc]
                            ELSE [ok |-> FALSE, minor |-> 0, fracCount |-> 0]

(* ---------------- grouping and decimal placement -------------------------- *)

RECURSIVE GroupLensRec(_, _, _, _)
GroupLensRec(toks, sep, curLen, acc) ==
  IF Len(toks) = 0 THEN Append(acc, curLen)
  ELSE IF Head(toks) = sep THEN GroupLensRec(Tail(toks), sep, 0, Append(acc, curLen))
  ELSE GroupLensRec(Tail(toks), sep, curLen + 1, acc)

ValidGroups(toks, st) ==
  LET lens == GroupLensRec(toks, st.gsep, 0, <<>>)
      k == Len(lens)
      latinOk == (k = 1 /\ lens[1] >= 1)
                 \/ (k >= 2 /\ lens[1] >= 1 /\ lens[1] <= 3 /\ lens[k] = 3
                     /\ \A j \in 2..(k - 1) : lens[j] = 3)
      indianOk == (k = 1 /\ lens[1] >= 1)
                  \/ (k >= 2 /\ lens[1] >= 1 /\ lens[1] <= 2 /\ lens[k] = 3
                      /\ \A j \in 2..(k - 1) : lens[j] = 2)
  IN IF k = 0 THEN FALSE
     ELSE IF st.grp = "INDIAN" THEN indianOk ELSE latinOk

IntPartOf(tag, cur, toks) ==
  LET st == ImpStyle(tag)
      nb == ParseNumBody(tag, cur, toks)
      fp == FirstTokIndex(nb.body, st.dsep, 1)
  IN IF ImpMinorUnits(cur) > 0 /\ fp > 0 THEN TakeSeq(nb.body, fp - 1)
     ELSE nb.body

GroupingPlacement(tag, cur, toks) ==
  LET nb == ParseNumBody(tag, cur, toks)
      st == ImpStyle(tag)
      mu == ImpMinorUnits(cur)
      dcnt == CountTok(nb.body, st.dsep)
      fp == FirstTokIndex(nb.body, st.dsep, 1)
      fracLen == IF mu > 0 /\ dcnt = 1 THEN Len(DropSeq(nb.body, fp)) ELSE 0
  IN nb.ok
     /\ (IF mu = 0 THEN dcnt = 0 ELSE dcnt = 1 /\ fracLen = mu)
     /\ ValidGroups(IntPartOf(tag, cur, toks), st)

(* ---------------- state sweep --------------------------------------------- *)

NL == Len(AllTags)
NC == Len(Currencies)
NA == Len(Amounts)
TotalStates == NL * NC * NA

VARIABLES
  idx,
  li,
  ci,
  ai,
  outA,
  outB,
  oracleOut,
  parsedOk,
  parsedMinor,
  parsedFrac

vars == <<idx, li, ci, ai, outA, outB, oracleOut, parsedOk, parsedMinor, parsedFrac>>

CurTag == AllTags[li + 1]
CurCur == Currencies[ci + 1]
CurAmt == Amounts[ai + 1]

Step(li0, ci0, ai0) ==
  LET tag == AllTags[li0 + 1]
      cur == Currencies[ci0 + 1]
      amt == Amounts[ai0 + 1]
      rendered == ImpFormat(tag, cur, amt)
      pr == ParseRendered(tag, cur, rendered)
  IN [outA |-> rendered,
      outB |-> ImpFormat(tag, cur, amt),
      oracleOut |-> OracleFormat(tag, cur, amt),
      parsedOk |-> pr.ok,
      parsedMinor |-> pr.minor,
      parsedFrac |-> pr.fracCount]

Init ==
  LET s == Step(0, 0, 0) IN
  /\ idx = 0 /\ li = 0 /\ ci = 0 /\ ai = 0
  /\ outA = s.outA /\ outB = s.outB /\ oracleOut = s.oracleOut
  /\ parsedOk = s.parsedOk /\ parsedMinor = s.parsedMinor /\ parsedFrac = s.parsedFrac

Next ==
  LET nxt == (idx + 1) % TotalStates
      nli == nxt % NL
      nci == (nxt \div NL) % NC
      nai == nxt \div (NL * NC)
      s == Step(nli, nci, nai)
  IN /\ idx' = nxt /\ li' = nli /\ ci' = nci /\ ai' = nai
     /\ outA' = s.outA /\ outB' = s.outB /\ oracleOut' = s.oracleOut
     /\ parsedOk' = s.parsedOk /\ parsedMinor' = s.parsedMinor
     /\ parsedFrac' = s.parsedFrac

Spec == Init /\ [][Next]_vars

(* ---------------- invariants --------------------------------------------- *)

TypeOk ==
  /\ idx \in 0..(TotalStates - 1)
  /\ li \in 0..(NL - 1)
  /\ ci \in 0..(NC - 1)
  /\ ai \in 0..(NA - 1)
  /\ outA \in Seq(Tokens)
  /\ outB \in Seq(Tokens)
  /\ oracleOut \in Seq(Tokens)
  /\ parsedOk \in BOOLEAN
  /\ parsedMinor \in -1000000000..1000000000
  /\ parsedFrac \in 0..4

OracleAgreement == outA = oracleOut

NoRounding ==
  ImplValid(CurTag) => parsedOk /\ parsedMinor = CurAmt

MinorDigitsExact ==
  ImplValid(CurTag) => parsedOk /\ parsedFrac = ImpMinorUnits(CurCur)

PlacementOk ==
  ImplValid(CurTag) => GroupingPlacement(CurTag, CurCur, outA)

Deterministic == outA = outB

FallbackOnInvalid ==
  ~ImplValid(CurTag) => outA = OracleFallback(CurCur, CurAmt)

CurrencySymbol ==
  ImplValid(CurTag) => TokensContain(outA, OracleCode(CurCur))

Inv ==
  /\ TypeOk
  /\ OracleAgreement
  /\ NoRounding
  /\ MinorDigitsExact
  /\ PlacementOk
  /\ Deterministic
  /\ FallbackOnInvalid
  /\ CurrencySymbol
=============================================================================
