----------------------- MODULE weregild_fx -----------------------
(*
  Protocol-level TLA+ model of weregild FX conversion (WER-14).

  Modelled from weregild/fx.blood (to_target, to_eur, eur_to) and
  weregild.model/model.blood (ref_fx_convert):

    - a finite currency table carries exact scaled minor-unit rates per
      EUR: EUR 1.0000, USD 1.0823, GBP 0.8412, JPY 160.50, KWD 0.3310
      (rates as integers scaled by 10^4; minor digits 2, 2, 2, 0, 3);
    - an amount in source minor units converts through the EUR cross with a
      single rounding into the target minor unit:
        minor = round(amount * rate(to) * 10^digits(to)
                      / (rate(from) * 10^digits(from)))
      with symmetric half-even ties;
    - from == to is the exact identity for every table currency;
    - an absent or unknown currency code (including the wrong case) fails
      std.Malformed and yields no converted amount.

  Finite abstraction:
    currencies {EUR, USD, GBP, JPY, KWD, ZZZ (absent), usd (wrong case)},
    source x target, amounts {-331, -1, 0, 1, 2, 5, 100, 331, 1234, 10000,
    50000}, scanned by a deterministic index.

  Independent oracle (never calls the implementation rounding predicate):
    an exact rational candidate search: OracleCandidates enumerates the
    integers bracketing amount * rate(to) * 10^digits(to) /
    (rate(from) * 10^digits(from)), OracleDist measures the integer
    residual and OracleBest picks the closest candidate with the even
    tie-break. OracleValue applies the WrongOracle flag. The oracle table
    and candidate rounding are written independently from ImplRound.

  Main config checks:
    TypeOk                   : state domains
    SingleRounding           : a successful conversion equals the oracle once
    RoundingErrorBound       : the converted minor unit is within half a
                               target minor unit of the exact rational
    FromEqualsToIdentity     : from == to converts to itself exactly
    UnknownRejected          : an absent or unknown code fails std.Malformed
    KnownAccepted            : every pair of table currencies converts
    OracleAgreement          : success agrees with the independent oracle
    Inv                      : conjunction of the above

  Mutants flip one flag at a time and must fail:
    DoubleRounding     : round to EUR minor units, then into the target
    IdentityBroken     : same-currency conversion returns amount + 1
    UnknownAccepted    : an absent code defaults to EUR
    WrongScale         : ignore the minor-digit difference between currencies
    WrongTie           : round ties away from zero instead of half-even
    WrongOracle        : the independent oracle is off by one
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  DoubleRounding,
  IdentityBroken,
  UnknownAccepted,
  WrongScale,
  WrongTie,
  WrongOracle

Currencies == <<"EUR", "USD", "GBP", "JPY", "KWD", "ZZZ", "usd">>
Targets == <<"EUR", "USD", "GBP", "JPY", "KWD", "ZZZ", "usd">>
KnownCurrencies == {"EUR", "USD", "GBP", "JPY", "KWD"}

Amounts == <<-331, -1, 0, 1, 2, 5, 100, 331, 1234, 10000, 50000>>

NS == Len(Currencies)
NT == Len(Targets)
NA == Len(Amounts)
TotalStates == NS * NT * NA

InputAt(i) ==
  LET ia == i % NA
      it == (i \div NA) % NT
      is == i \div (NA * NT)
  IN [src |-> Currencies[is + 1],
      dst |-> Targets[it + 1],
      amount |-> Amounts[ia + 1]]

Abs(x) == IF x < 0 THEN -x ELSE x

Pow10(d) ==
  CASE d = 0 -> 1
    [] d = 2 -> 100
    [] d = 3 -> 1000
    [] OTHER -> 1

(* ---------------- implementation: currency table and rounding ---------------- *)

ImplKnown(c) == c \in KnownCurrencies

ImplRate(c) ==
  CASE c = "EUR" -> 10000
    [] c = "USD" -> 10823
    [] c = "GBP" -> 8412
    [] c = "JPY" -> 1605000
    [] c = "KWD" -> 3310
    [] OTHER -> 10000

ImplDigits(c) ==
  CASE c = "JPY" -> 0
    [] c = "KWD" -> 3
    [] OTHER -> 2

ImplLookup(c) ==
  IF ImplKnown(c)
  THEN [ok |-> TRUE, rate |-> ImplRate(c), digits |-> ImplDigits(c)]
  ELSE IF UnknownAccepted
       THEN [ok |-> TRUE, rate |-> 10000, digits |-> 2]
       ELSE [ok |-> FALSE, rate |-> 0, digits |-> 0]

RECURSIVE Gcd(_, _)
Gcd(a, b) == IF b = 0 THEN a ELSE Gcd(b, a % b)

(* exact ratio reduction so every intermediate fits in a 32-bit integer *)
ReduceRatio(amount, srcFac, dstFac) ==
  LET den0 == srcFac
      g1 == Gcd(Abs(amount), den0)
      a1 == amount \div g1
      den1 == den0 \div g1
      g2 == Gcd(dstFac, den1)
  IN [num |-> a1 * (dstFac \div g2), den |-> den1 \div g2]

ImplFac(c) == ImplRate(c) * Pow10(ImplDigits(c))

RoundImplPos(num, den) ==
  LET q == num \div den
      r == num % den
  IN IF WrongTie
     THEN IF 2 * r >= den THEN q + 1 ELSE q
     ELSE IF 2 * r > den THEN q + 1
          ELSE IF 2 * r < den THEN q
               ELSE IF q % 2 = 0 THEN q ELSE q + 1

RoundImpl(num, den) ==
  IF num < 0 THEN -RoundImplPos(-num, den) ELSE RoundImplPos(num, den)

ImplConvert(amount, src, dst) ==
  LET from == ImplLookup(src)
      to == ImplLookup(dst)
  IN IF ~from.ok \/ ~to.ok
     THEN [ok |-> FALSE, minor |-> 0, reason |-> "Malformed"]
     ELSE LET base0 ==
                    IF DoubleRounding
                    THEN LET euRatio == ReduceRatio(amount, ImplFac(src),
                                                    ImplFac("EUR"))
                             eu == RoundImpl(euRatio.num, euRatio.den)
                             r2 == ReduceRatio(eu, ImplFac("EUR"), ImplFac(dst))
                         IN RoundImpl(r2.num, r2.den)
                    ELSE IF WrongScale
                         THEN LET r0 == ReduceRatio(amount, ImplRate(src),
                                                    ImplRate(dst))
                              IN RoundImpl(r0.num, r0.den)
                         ELSE LET r1 == ReduceRatio(amount, ImplFac(src),
                                                    ImplFac(dst))
                              IN RoundImpl(r1.num, r1.den)
              base1 == IF IdentityBroken /\ src = dst THEN amount + 1 ELSE base0
          IN [ok |-> TRUE, minor |-> base1, reason |-> "None"]

(* ---------------- independent exact FX oracle ---------------- *)

OracleKnown(c) == c \in KnownCurrencies

OracleRate(c) ==
  CASE c = "EUR" -> 10000
    [] c = "USD" -> 10823
    [] c = "GBP" -> 8412
    [] c = "JPY" -> 1605000
    [] c = "KWD" -> 3310
    [] OTHER -> 1

OracleDigits(c) ==
  CASE c = "JPY" -> 0
    [] c = "KWD" -> 3
    [] OTHER -> 2

OracleCandidates(num, den) == {num \div den, (num \div den) + 1}

OracleDist(num, den, k) ==
  IF num >= k * den THEN num - k * den ELSE k * den - num

OracleBest(num, den, k) ==
  \A j \in OracleCandidates(num, den) :
    OracleDist(num, den, k) <= OracleDist(num, den, j)
    /\ (OracleDist(num, den, k) < OracleDist(num, den, j)
        \/ k = j \/ k % 2 = 0)

OracleRoundPos(num, den) ==
  CHOOSE k \in OracleCandidates(num, den) : OracleBest(num, den, k)

OracleRound(num, den) ==
  IF num < 0 THEN -OracleRoundPos(-num, den) ELSE OracleRoundPos(num, den)

OracleFac(c) == OracleRate(c) * Pow10(OracleDigits(c))

OracleRatio(amount, src, dst) ==
  LET den0 == OracleFac(src)
      g1 == Gcd(Abs(amount), den0)
      a1 == amount \div g1
      den1 == den0 \div g1
      g2 == Gcd(OracleFac(dst), den1)
  IN [num |-> a1 * (OracleFac(dst) \div g2), den |-> den1 \div g2]

OracleExact(amount, src, dst) ==
  IF ~OracleKnown(src) \/ ~OracleKnown(dst)
  THEN [ok |-> FALSE, minor |-> 0]
  ELSE LET r == OracleRatio(amount, src, dst)
       IN [ok |-> TRUE, minor |-> OracleRound(r.num, r.den)]

OracleValue(amount, src, dst) ==
  LET o == OracleExact(amount, src, dst)
  IN IF WrongOracle /\ o.ok
     THEN [ok |-> TRUE, minor |-> o.minor + 1]
     ELSE o

ExactNum(amount, src, dst) == (OracleRatio(amount, src, dst)).num

ExactDen(amount, src, dst) == (OracleRatio(amount, src, dst)).den

(* ---------------- state machine over the finite input grid ---------------- *)

VARIABLES
  idx,
  src,
  dst,
  amount,
  ok,
  minor,
  failure

vars == <<idx, src, dst, amount, ok, minor, failure>>

TypeOk ==
  /\ idx \in 0..(TotalStates - 1)
  /\ src \in {Currencies[i] : i \in 1..NS}
  /\ dst \in {Targets[i] : i \in 1..NT}
  /\ amount \in {Amounts[i] : i \in 1..NA}
  /\ ok \in BOOLEAN
  /\ minor \in -20000000..20000000
  /\ failure \in {"None", "Malformed"}

Init ==
  LET inp == InputAt(0)
      res == ImplConvert(inp.amount, inp.src, inp.dst)
  IN /\ idx = 0
     /\ src = inp.src
     /\ dst = inp.dst
     /\ amount = inp.amount
     /\ ok = res.ok
     /\ minor = res.minor
     /\ failure = res.reason

Next ==
  LET nxt == (idx + 1) % TotalStates
      inp == InputAt(nxt)
      res == ImplConvert(inp.amount, inp.src, inp.dst)
  IN /\ idx' = nxt
     /\ src' = inp.src
     /\ dst' = inp.dst
     /\ amount' = inp.amount
     /\ ok' = res.ok
     /\ minor' = res.minor
     /\ failure' = res.reason

Spec == Init /\ [][Next]_vars

SingleRounding ==
  ok => minor = OracleValue(amount, src, dst).minor

RoundingErrorBound ==
  ok => 2 * Abs(ExactNum(amount, src, dst) - minor * ExactDen(amount, src, dst))
        <= ExactDen(amount, src, dst)

FromEqualsToIdentity ==
  (ImplKnown(src) /\ src = dst) =>
    (ok /\ minor = amount /\ failure = "None")

UnknownRejected ==
  (~ImplKnown(src) \/ ~ImplKnown(dst)) =>
    (~ok /\ failure = "Malformed" /\ minor = 0)

KnownAccepted ==
  (ImplKnown(src) /\ ImplKnown(dst)) =>
    (ok /\ failure = "None")

OracleAgreement ==
  ok = OracleValue(amount, src, dst).ok

Inv ==
  /\ TypeOk
  /\ SingleRounding
  /\ RoundingErrorBound
  /\ FromEqualsToIdentity
  /\ UnknownRejected
  /\ KnownAccepted
  /\ OracleAgreement
=============================================================================
