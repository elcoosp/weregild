----------------------- MODULE weregild_money_parse -----------------------
(*
  Protocol-level TLA+ model of WER-08: Money.parse is total and exact.

  Modelled from weregild/money.blood (Money.parse, Money.format) and the
  decimal grammar exercised by weregild/parse_model_tests.blood:

    - a finite input token table carries digits, separators, signs,
      currency codes and malformed token classes;
    - every input has a currency in {JPY, EUR, KWD}, a sign in {-1, 0, 1}
      and one token from a finite table of plain decimals, exponent forms
      and malformed tokens;
    - Money.parse accepts an input only when the decimal value is exactly
      representable in the currency's minor units (no silent rounding);
      malformed tokens fail std.Malformed, values with sub-minor precision
      fail decimal.Inexact, and an exponent outside the bounded range fails
      std.Overflow;
    - Money.format emits the canonical plain decimal token with exactly the
      currency's minor-unit digits; parsing the formatted token returns the
      same value, sign and scale; zero is always positive (no negative zero).

  Independent oracle (never calls the implementation predicates):
    OracleMinorUnits holds its own currency table, OraclePow10 is a
    separate lookup table, OracleParse computes acceptance and the exact
    minor value from its own grammar rules, OracleFormat emits its own
    canonical token. WrongOracle perturbs the oracle result so the
    oracle-non-identity mutant proves the oracle is not an identity copy.

  Main config checks:
    TypeOk                     : state domains and bounds
    TotalNoTrap                : every input yields an accepted Money or a
                                 declared error, never an undeclared failure
    MalformedRefused           : malformed token classes fail std.Malformed
    ParseOracleAgreement       : parse verdict and minor value agree with the
                                 independent exact parse oracle
    NoSilentRounding           : sub-minor precision fails decimal.Inexact
    ExponentBound              : accepted exponents stay in the bounded range
                                 and out-of-range exponents fail std.Overflow
    MinorBounds                : every accepted minor value stays bounded and
                                 carries the currency's scale
    FormatTokenWellFormed      : an accepted Money formats to a parseable token
    ReparseIdentity            : parse -> format -> parse yields the same
                                 minor value, scale and sign
    FormatOracleAgreement      : format agrees with the independent format
                                 oracle
    NoNegativeZero             : zero formats with a positive sign
    Inv                        : conjunction of the above

  Mutants flip one flag at a time and must fail:
    MalformedAccepted          : malformed tokens are accepted instead of
                                 failing std.Malformed
    ParseLosesPrecision        : an accepted parse truncates the minor value
    FormatNotParseable         : format emits a malformed token
    NegativeZero               : zero formats with a negative sign
    RoundingAccepted           : sub-minor digits are rounded instead of
                                 failing decimal.Inexact
    WrongOracle                : the independent parse oracle is off by one
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  MalformedAccepted,
  ParseLosesPrecision,
  FormatNotParseable,
  NegativeZero,
  RoundingAccepted,
  WrongOracle

Currencies == <<"JPY", "EUR", "KWD">>
Signs == <<-1, 0, 1>>

Tokens == <<
  [kind |-> "plain", hasInt |-> TRUE, sep |-> "none", ip |-> 0,
   fd |-> 0, fv |-> 0, exp |-> 0, label |-> "zero"],
  [kind |-> "plain", hasInt |-> TRUE, sep |-> "none", ip |-> 1,
   fd |-> 0, fv |-> 0, exp |-> 0, label |-> "one"],
  [kind |-> "plain", hasInt |-> TRUE, sep |-> "none", ip |-> 12,
   fd |-> 0, fv |-> 0, exp |-> 0, label |-> "twelve"],
  [kind |-> "plain", hasInt |-> TRUE, sep |-> "none", ip |-> 123,
   fd |-> 0, fv |-> 0, exp |-> 0, label |-> "one23"],
  [kind |-> "plain", hasInt |-> TRUE, sep |-> "point", ip |-> 1,
   fd |-> 1, fv |-> 5, exp |-> 0, label |-> "one_point_five"],
  [kind |-> "plain", hasInt |-> TRUE, sep |-> "point", ip |-> 1,
   fd |-> 2, fv |-> 50, exp |-> 0, label |-> "one_point_fifty"],
  [kind |-> "plain", hasInt |-> TRUE, sep |-> "point", ip |-> 1,
   fd |-> 3, fv |-> 234, exp |-> 0, label |-> "one_point_two_three_four"],
  [kind |-> "plain", hasInt |-> TRUE, sep |-> "point", ip |-> 1,
   fd |-> 4, fv |-> 2345, exp |-> 0, label |-> "one_point_two_three_four_five"],
  [kind |-> "plain", hasInt |-> TRUE, sep |-> "point", ip |-> 1,
   fd |-> 4, fv |-> 2300, exp |-> 0, label |-> "trailing_zero_eur"],
  [kind |-> "plain", hasInt |-> TRUE, sep |-> "point", ip |-> 12,
   fd |-> 3, fv |-> 340, exp |-> 0, label |-> "trailing_zero_plain"],
  [kind |-> "plain", hasInt |-> TRUE, sep |-> "point", ip |-> 1,
   fd |-> 3, fv |-> 5, exp |-> 0, label |-> "sub_minor_eur"],
  [kind |-> "plain", hasInt |-> TRUE, sep |-> "point", ip |-> 1,
   fd |-> 2, fv |-> 2, exp |-> 0, label |-> "one_point_two"],
  [kind |-> "plain", hasInt |-> TRUE, sep |-> "point", ip |-> 0,
   fd |-> 3, fv |-> 1, exp |-> 0, label |-> "tiny"],
  [kind |-> "plain", hasInt |-> TRUE, sep |-> "point", ip |-> 1,
   fd |-> 4, fv |-> 2340, exp |-> 0, label |-> "trailing_zero_kwd"],
  [kind |-> "exp", hasInt |-> TRUE, sep |-> "none", ip |-> 1,
   fd |-> 0, fv |-> 0, exp |-> 3, label |-> "exp_one_e3"],
  [kind |-> "exp", hasInt |-> TRUE, sep |-> "none", ip |-> 1,
   fd |-> 0, fv |-> 0, exp |-> -2, label |-> "exp_one_e_minus2"],
  [kind |-> "exp", hasInt |-> TRUE, sep |-> "none", ip |-> 1,
   fd |-> 0, fv |-> 0, exp |-> -3, label |-> "exp_one_e_minus3"],
  [kind |-> "exp", hasInt |-> TRUE, sep |-> "none", ip |-> 1,
   fd |-> 0, fv |-> 0, exp |-> -4, label |-> "exp_one_e_minus4"],
  [kind |-> "exp", hasInt |-> TRUE, sep |-> "point", ip |-> 1,
   fd |-> 1, fv |-> 5, exp |-> 2, label |-> "exp_one_point_five_e2"],
  [kind |-> "exp", hasInt |-> TRUE, sep |-> "none", ip |-> 1,
   fd |-> 0, fv |-> 0, exp |-> 4, label |-> "exp_out_of_bound"],
  [kind |-> "exp", hasInt |-> TRUE, sep |-> "none", ip |-> 0,
   fd |-> 0, fv |-> 0, exp |-> -4, label |-> "exp_zero_e_minus4"],
  [kind |-> "bad", hasInt |-> FALSE, sep |-> "none", ip |-> 0,
   fd |-> 0, fv |-> 0, exp |-> 0, label |-> "empty"],
  [kind |-> "bad", hasInt |-> FALSE, sep |-> "point", ip |-> 0,
   fd |-> 0, fv |-> 0, exp |-> 0, label |-> "bare_dot"],
  [kind |-> "bad", hasInt |-> FALSE, sep |-> "none", ip |-> 0,
   fd |-> 0, fv |-> 0, exp |-> 0, label |-> "sign_only"],
  [kind |-> "bad", hasInt |-> TRUE, sep |-> "comma", ip |-> 1,
   fd |-> 2, fv |-> 0, exp |-> 0, label |-> "bad_separator"],
  [kind |-> "bad", hasInt |-> FALSE, sep |-> "none", ip |-> 0,
   fd |-> 0, fv |-> 0, exp |-> 0, label |-> "non_digit"],
  [kind |-> "bad", hasInt |-> TRUE, sep |-> "point", ip |-> 1,
   fd |-> 2, fv |-> 2, exp |-> 0, label |-> "double_dot"],
  [kind |-> "bad", hasInt |-> TRUE, sep |-> "none", ip |-> 1,
   fd |-> 0, fv |-> 0, exp |-> 0, label |-> "bad_exponent"],
  [kind |-> "bad", hasInt |-> FALSE, sep |-> "none", ip |-> 0,
   fd |-> 0, fv |-> 0, exp |-> 0, label |-> "whitespace"]
>>

MaxMinor == 10000000
ExpMax == 3
ExpMin == -4

NC == Len(Currencies)
NS == Len(Signs)
NT == Len(Tokens)
TotalStates == NC * NS * NT

InputAt(i) ==
  LET ic == i % NC
      isg == (i \div NC) % NS
      it == (i \div (NC * NS)) % NT
  IN [cur |-> Currencies[ic + 1],
      sign |-> Signs[isg + 1],
      tok |-> Tokens[it + 1]]

(* ---------------- implementation: Money.parse / Money.format ---------------- *)

ImplMinorUnits(c) ==
  CASE c = "JPY" -> 0
    [] c = "EUR" -> 2
    [] c = "KWD" -> 3
    [] OTHER -> 0

ImplStructOk(t) ==
  /\ t.kind \in {"plain", "exp"}
  /\ t.hasInt = TRUE
  /\ t.sep \in {"none", "point"}
  /\ (t.sep = "none" => t.fd = 0)
  /\ (t.sep = "point" => t.fd > 0)

ImplLosePrecision(v) ==
  IF v >= 0
  THEN (v \div 10) * 10
  ELSE 0 - (((0 - v) \div 10) * 10)

ImplApplySign(s, mag) ==
  IF s = -1 THEN 0 - mag ELSE mag

ImplParse(c, s, t) ==
  LET mu == ImplMinorUnits(c)
      mant == t.ip * (10 ^ t.fd) + t.fv
      shift == t.exp + mu - t.fd
  IN IF ~ImplStructOk(t)
     THEN IF MalformedAccepted
          THEN [ok |-> TRUE, minor |-> 0, reason |-> "None", scale |-> mu]
          ELSE [ok |-> FALSE, minor |-> 0, reason |-> "Malformed", scale |-> mu]
     ELSE IF t.exp > ExpMax
          THEN [ok |-> FALSE, minor |-> 0, reason |-> "Overflow", scale |-> mu]
          ELSE IF t.exp < ExpMin
               THEN [ok |-> FALSE, minor |-> 0, reason |-> "Inexact", scale |-> mu]
               ELSE IF shift >= 0
                    THEN LET mag == mant * (10 ^ shift)
                             signed == ImplApplySign(s, mag)
                             val == IF ParseLosesPrecision THEN ImplLosePrecision(signed) ELSE signed
                         IN IF mag > MaxMinor
                            THEN [ok |-> FALSE, minor |-> 0, reason |-> "Overflow", scale |-> mu]
                            ELSE [ok |-> TRUE, minor |-> val, reason |-> "None", scale |-> mu]
                    ELSE LET d == 10 ^ (0 - shift)
                         IN IF mant % d = 0
                            THEN LET mag == mant \div d
                                     signed == ImplApplySign(s, mag)
                                     val == IF ParseLosesPrecision THEN ImplLosePrecision(signed) ELSE signed
                                 IN [ok |-> TRUE, minor |-> val, reason |-> "None", scale |-> mu]
                            ELSE IF RoundingAccepted
                                 THEN LET mag == mant \div d
                                          signed == ImplApplySign(s, mag)
                                          val == IF ParseLosesPrecision THEN ImplLosePrecision(signed) ELSE signed
                                      IN [ok |-> TRUE, minor |-> val, reason |-> "None", scale |-> mu]
                                 ELSE [ok |-> FALSE, minor |-> 0, reason |-> "Inexact", scale |-> mu]

ImplFormat(c, v) ==
  LET mu == ImplMinorUnits(c)
      p10 == 10 ^ mu
      av == IF v < 0 THEN 0 - v ELSE v
      whole == av \div p10
      rest == av % p10
      negSign == IF v < 0 THEN -1 ELSE 0
      sgn == IF NegativeZero /\ v = 0 THEN -1 ELSE negSign
      kind == IF FormatNotParseable THEN "bad" ELSE "plain"
  IN [sign |-> sgn,
      kind |-> kind,
      hasInt |-> TRUE,
      sep |-> IF mu = 0 THEN "none" ELSE "point",
      ip |-> whole,
      fd |-> mu,
      fv |-> rest,
      exp |-> 0,
      label |-> "formatted"]

(* ---------------- independent exact parse/format oracle ---------------- *)

OracleMinorUnits(c) ==
  CASE c = "JPY" -> 0
    [] c = "EUR" -> 2
    [] c = "KWD" -> 3
    [] OTHER -> 0

OraclePow10(n) ==
  CASE n = 0 -> 1
    [] n = 1 -> 10
    [] n = 2 -> 100
    [] n = 3 -> 1000
    [] n = 4 -> 10000
    [] n = 5 -> 100000
    [] n = 6 -> 1000000
    [] n = 7 -> 10000000
    [] n = 8 -> 100000000
    [] OTHER -> 1

OracleStructOk(t) ==
  /\ t.kind \in {"plain", "exp"}
  /\ t.hasInt
  /\ t.sep \in {"none", "point"}
  /\ (t.sep = "none" => t.fd = 0)
  /\ (t.sep = "point" => t.fd > 0)

OracleParse(c, s, t) ==
  LET mu == OracleMinorUnits(c)
      mant == t.ip * OraclePow10(t.fd) + t.fv
      sh == t.exp + mu - t.fd
      base ==
        IF ~OracleStructOk(t) \/ t.exp > ExpMax
        THEN [ok |-> FALSE, minor |-> 0]
        ELSE IF t.exp < ExpMin
             THEN [ok |-> FALSE, minor |-> 0]
             ELSE IF sh >= 0
                  THEN LET mag == mant * OraclePow10(sh)
                       IN IF mag > MaxMinor
                          THEN [ok |-> FALSE, minor |-> 0]
                          ELSE [ok |-> TRUE,
                                minor |-> IF s = -1 THEN 0 - mag ELSE mag]
                  ELSE LET d == OraclePow10(0 - sh)
                       IN IF mant % d = 0
                          THEN LET mag == mant \div d
                               IN [ok |-> TRUE,
                                   minor |-> IF s = -1 THEN 0 - mag ELSE mag]
                          ELSE [ok |-> FALSE, minor |-> 0]
  IN IF WrongOracle /\ base.ok
     THEN [ok |-> base.ok, minor |-> base.minor + 1]
     ELSE base

OracleFormat(c, v) ==
  LET mu == OracleMinorUnits(c)
      p10 == OraclePow10(mu)
      av == IF v < 0 THEN 0 - v ELSE v
      whole == av \div p10
      rest == av % p10
      sgn == IF v < 0 THEN -1 ELSE 0
  IN [sign |-> sgn,
      kind |-> "plain",
      hasInt |-> TRUE,
      sep |-> IF mu = 0 THEN "none" ELSE "point",
      ip |-> whole,
      fd |-> mu,
      fv |-> rest,
      exp |-> 0,
      label |-> "formatted"]

MalformedToken(t) ==
  ~(t.kind = "plain" \/ t.kind = "exp")
  \/ ~t.hasInt
  \/ ~(t.sep = "none" \/ t.sep = "point")
  \/ (t.sep = "none" /\ t.fd /= 0)
  \/ (t.sep = "point" /\ t.fd = 0)

OracleWouldInexact(c, t) ==
  LET mu == OracleMinorUnits(c)
      mant == t.ip * OraclePow10(t.fd) + t.fv
      sh == t.exp + mu - t.fd
  IN OracleStructOk(t)
     /\ t.exp >= ExpMin
     /\ t.exp <= ExpMax
     /\ sh < 0
     /\ mant % OraclePow10(0 - sh) /= 0

Abs(v) == IF v < 0 THEN 0 - v ELSE v

DeclaredErrors == {"Malformed", "Inexact", "Overflow", "InvalidScale"}
AllReasons == {"None", "Malformed", "Inexact", "Overflow", "InvalidScale"}

(* ---------------- state ---------------- *)

VARIABLES
  idx,
  cur,
  sign,
  tok,
  parsedOk,
  parsedMinor,
  parsedReason,
  parsedScale,
  fmt,
  reparsedOk,
  reparsedMinor,
  reparsedReason,
  reparsedScale

vars == <<idx, cur, sign, tok, parsedOk, parsedMinor, parsedReason, parsedScale,
          fmt, reparsedOk, reparsedMinor, reparsedReason, reparsedScale>>

TypeOk ==
  /\ idx \in 0..(TotalStates - 1)
  /\ cur \in {Currencies[j] : j \in 1..NC}
  /\ sign \in {-1, 0, 1}
  /\ tok \in {Tokens[j] : j \in 1..NT}
  /\ parsedOk \in BOOLEAN
  /\ parsedMinor \in -100000000..100000000
  /\ parsedReason \in AllReasons
  /\ parsedScale \in 0..3
  /\ fmt.kind \in {"plain", "exp", "bad"}
  /\ fmt.hasInt \in BOOLEAN
  /\ fmt.sep \in {"none", "point", "comma"}
  /\ fmt.sign \in {-1, 0, 1}
  /\ fmt.ip \in 0..100000000
  /\ fmt.fd \in 0..4
  /\ fmt.fv \in 0..10000
  /\ fmt.exp \in -4..4
  /\ reparsedOk \in BOOLEAN
  /\ reparsedMinor \in -100000000..100000000
  /\ reparsedReason \in AllReasons
  /\ reparsedScale \in 0..3

Init ==
  LET inp == InputAt(0)
      p == ImplParse(inp.cur, inp.sign, inp.tok)
      f == ImplFormat(inp.cur, p.minor)
      r == ImplParse(inp.cur, f.sign, f)
  IN /\ idx = 0
     /\ cur = inp.cur
     /\ sign = inp.sign
     /\ tok = inp.tok
     /\ parsedOk = p.ok
     /\ parsedMinor = p.minor
     /\ parsedReason = p.reason
     /\ parsedScale = p.scale
     /\ fmt = f
     /\ reparsedOk = r.ok
     /\ reparsedMinor = r.minor
     /\ reparsedReason = r.reason
     /\ reparsedScale = r.scale

Next ==
  LET nxt == (idx + 1) % TotalStates
      inp == InputAt(nxt)
      p == ImplParse(inp.cur, inp.sign, inp.tok)
      f == ImplFormat(inp.cur, p.minor)
      r == ImplParse(inp.cur, f.sign, f)
  IN /\ idx' = nxt
     /\ cur' = inp.cur
     /\ sign' = inp.sign
     /\ tok' = inp.tok
     /\ parsedOk' = p.ok
     /\ parsedMinor' = p.minor
     /\ parsedReason' = p.reason
     /\ parsedScale' = p.scale
     /\ fmt' = f
     /\ reparsedOk' = r.ok
     /\ reparsedMinor' = r.minor
     /\ reparsedReason' = r.reason
     /\ reparsedScale' = r.scale

Spec == Init /\ [][Next]_vars

(* ---------------- invariants ---------------- *)

TotalNoTrap ==
  /\ (parsedOk => parsedReason = "None")
  /\ (~parsedOk => parsedReason \in DeclaredErrors)
  /\ parsedOk \/ ~parsedOk

MalformedRefused ==
  MalformedToken(tok) => (~parsedOk /\ parsedReason = "Malformed")

ParseOracleAgreement ==
  parsedOk = OracleParse(cur, sign, tok).ok
  /\ (parsedOk => parsedMinor = OracleParse(cur, sign, tok).minor)

NoSilentRounding ==
  OracleWouldInexact(cur, tok) => (~parsedOk /\ parsedReason = "Inexact")

ExponentBound ==
  /\ (tok.exp > ExpMax => (~parsedOk /\ parsedReason = "Overflow"))
  /\ (parsedOk => (tok.exp >= ExpMin /\ tok.exp <= ExpMax))

MinorBounds ==
  Abs(parsedMinor) <= MaxMinor
  /\ parsedScale = OracleMinorUnits(cur)

FormatTokenWellFormed ==
  parsedOk =>
    (/\ fmt.kind = "plain"
     /\ fmt.hasInt = TRUE
     /\ fmt.sep \in {"none", "point"}
     /\ (fmt.sep = "none" => fmt.fd = 0)
     /\ (fmt.sep = "point" => fmt.fd > 0)
     /\ fmt.sign \in {-1, 0, 1})

ReparseIdentity ==
  parsedOk =>
    (/\ reparsedOk
     /\ reparsedReason = "None"
     /\ reparsedMinor = parsedMinor
     /\ reparsedScale = parsedScale
     /\ reparsedScale = OracleMinorUnits(cur)
     /\ fmt.sign = IF parsedMinor < 0 THEN -1 ELSE 0)

FormatOracleAgreement ==
  parsedOk => fmt = OracleFormat(cur, parsedMinor)

NoNegativeZero ==
  parsedOk /\ parsedMinor = 0 => fmt.sign = 0

Inv ==
  /\ TypeOk
  /\ TotalNoTrap
  /\ MalformedRefused
  /\ ParseOracleAgreement
  /\ NoSilentRounding
  /\ ExponentBound
  /\ MinorBounds
  /\ FormatTokenWellFormed
  /\ ReparseIdentity
  /\ FormatOracleAgreement
  /\ NoNegativeZero
=============================================================================
