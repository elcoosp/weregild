----------------------- MODULE weregild_fx_settle -----------------------
(*
  Protocol-level TLA+ model of weregild cross-currency settlement (WER-37).

  Modelled from weregild/fx.blood (to_target, EUR cross rate) and
  weregild/reconcile.blood (settle_converted):

    - a finite currency table carries EUR, USD and KWD with exact scaled
      minor-unit rates per EUR (EUR 10000, USD 10823, KWD 33100); a code not
      in the table is unknown;
    - a payment amount in source minor units converts through the EUR cross
      with a single rounding into the target (invoice) currency:
        converted = round(amount * rate(target) / rate(source))
      using half-even ties;
    - a same-currency conversion is the identity for a table currency;
    - an unknown source or target code, or a converted amount of zero or
      below, fails std.Malformed and leaves the settlement untouched;
    - a successful converted payment settles an invoice of gross minor units
      with the WER-34 rules: applied = min(converted, gross), paid = applied,
      outstanding = gross - applied.

  Finite abstraction:
    currencies {EUR, USD, KWD, ZZZ (unknown)}, source x target, payment
    amounts {-100, 0, 1, 2, 7, 8, 50, 500, 2337, 10000, 10823, 50000}, invoice
    gross {1, 100, 5000, 10000, 100000}, scanned by a deterministic index.

  Independent oracle (never calls the implementation rounding predicate):
    an exact rational candidate search: OracleCandidates enumerates the
    integers near amount * rate(target) / rate(source), OracleDist measures
    the integer residual, and OracleBest picks the closest candidate with the
    even tie-break. OracleValue applies the WrongOracle flag. The oracle
    table and candidate rounding are written independently from ImplRound.

  Main config checks:
    TypeOk               : state domains and bounds
    SameCurrencyIdentity : a same-currency table payment converts to itself
    SingleRounding       : a successful conversion equals the oracle once
    ConvertedPositive    : a successful conversion is strictly positive
    UnknownRejected      : an unknown source or target code is refused
    ZeroNegativeRejected : a payment <= 0 or converting to <= 0 is refused
    OracleAgreement      : success and value agree with the oracle
    SettlementConservation: paid + outstanding = gross
    PaidBounds           : 0 <= paid <= gross
    AppliedMatches       : applied = min(converted, gross), 0 on refusal
    FailedNoSettlement   : a refused conversion leaves the invoice unpaid
    SettlementOracleAgree: paid/outstanding equal an independent oracle
    Inv                  : conjunction of the above

  Mutants flip one flag at a time and must fail:
    DoubleConversion     : convert to EUR minor rounded, then to target really
    WrongCrossOrder      : amount * rate(source) / rate(target)
    UnknownAccepted      : an unknown code defaults to rate 10000
    RoundedTwice         : round the converted minor amount a second time
    ZeroAccepted         : accept a converted amount of zero or below
    IdentityBroken       : same-currency conversion returns amount + 1
    WrongOracle          : the independent oracle is off by one
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  DoubleConversion,
  WrongCrossOrder,
  UnknownAccepted,
  RoundedTwice,
  ZeroAccepted,
  IdentityBroken,
  WrongOracle

Currencies == <<"EUR", "USD", "KWD", "ZZZ">>
Targets == <<"EUR", "USD", "KWD", "ZZZ">>
KnownCurrencies == {"EUR", "USD", "KWD"}

Amounts == <<-100, 0, 1, 2, 7, 8, 50, 500, 2337, 10000, 10823, 50000>>
Grosses == <<1, 100, 5000, 10000, 100000>>

NS == Len(Currencies)
NT == Len(Targets)
NA == Len(Amounts)
NG == Len(Grosses)
TotalStates == NS * NT * NA * NG

InputAt(i) ==
  LET ia == i % NA
      ig == (i \div NA) % NG
      it == (i \div (NA * NG)) % NT
      is == i \div (NA * NG * NT)
  IN [src |-> Currencies[is + 1],
      dst |-> Targets[it + 1],
      amount |-> Amounts[ia + 1],
      gross |-> Grosses[ig + 1]]

(* ---------------- implementation: currency table and rounding ---------------- *)

ImplKnown(c) == c \in KnownCurrencies

ImplRate(c) ==
  CASE c = "EUR" -> 10000
    [] c = "USD" -> 10823
    [] c = "KWD" -> 33100
    [] OTHER -> 10000

ImplLookup(c) ==
  IF ImplKnown(c)
  THEN [ok |-> TRUE, rate |-> ImplRate(c)]
  ELSE IF UnknownAccepted
       THEN [ok |-> TRUE, rate |-> 10000]
       ELSE [ok |-> FALSE, rate |-> 0]

RoundHalfEvenPos(num, den) ==
  LET q == num \div den
      r == num % den
  IN IF 2 * r > den THEN q + 1
     ELSE IF 2 * r < den THEN q
     ELSE IF q % 2 = 0 THEN q ELSE q + 1

RoundHalfEven(num, den) ==
  IF num < 0 THEN -RoundHalfEvenPos(-num, den) ELSE RoundHalfEvenPos(num, den)

ImplConvert(amount, src, dst) ==
  LET from == ImplLookup(src)
      to == ImplLookup(dst)
  IN IF ~from.ok \/ ~to.ok
     THEN [ok |-> FALSE, minor |-> 0, reason |-> "Malformed"]
     ELSE LET base0 ==
                    IF DoubleConversion
                    THEN LET eu == RoundHalfEven(amount * 10000, from.rate)
                         IN RoundHalfEven(eu * to.rate, 10000)
                    ELSE IF WrongCrossOrder
                         THEN RoundHalfEven(amount * from.rate, to.rate)
                         ELSE RoundHalfEven(amount * to.rate, from.rate)
              base1 == IF IdentityBroken /\ src = dst THEN amount + 1 ELSE base0
              base2 == IF RoundedTwice THEN RoundHalfEven(base1, 10) * 10 ELSE base1
          IN IF ZeroAccepted
             THEN [ok |-> TRUE, minor |-> base2, reason |-> "None"]
             ELSE IF base2 <= 0
                  THEN [ok |-> FALSE, minor |-> 0, reason |-> "Malformed"]
                  ELSE [ok |-> TRUE, minor |-> base2, reason |-> "None"]

(* ---------------- independent exact FX oracle ---------------- *)

OracleKnown(c) == c \in KnownCurrencies

OracleRate(c) ==
  CASE c = "EUR" -> 10000
    [] c = "USD" -> 10823
    [] c = "KWD" -> 33100
    [] OTHER -> 1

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

OracleExact(amount, src, dst) ==
  IF ~OracleKnown(src) \/ ~OracleKnown(dst)
  THEN [ok |-> FALSE, minor |-> 0]
  ELSE LET v == OracleRound(amount * OracleRate(dst), OracleRate(src))
       IN [ok |-> v > 0, minor |-> v]

OracleValue(amount, src, dst) ==
  LET o == OracleExact(amount, src, dst)
  IN IF WrongOracle /\ src /= dst /\ amount > 0 /\ o.ok
     THEN [ok |-> o.minor + 1 > 0, minor |-> o.minor + 1]
     ELSE o

OraclePaid(amount, src, dst, gross) ==
  LET o == OracleValue(amount, src, dst)
  IN IF o.ok THEN (IF o.minor > gross THEN gross ELSE o.minor) ELSE 0

OracleOutstanding(amount, src, dst, gross) ==
  gross - OraclePaid(amount, src, dst, gross)

(* ---------------- settlement over the converted payment ---------------- *)

Settle(res, gross) ==
  IF res.ok
  THEN LET v == IF res.minor > gross THEN gross ELSE res.minor
       IN [applied |-> v, paid |-> v, outstanding |-> gross - v]
  ELSE [applied |-> 0, paid |-> 0, outstanding |-> gross]

VARIABLES
  idx,
  src,
  dst,
  amount,
  gross,
  ok,
  minor,
  failure,
  applied,
  paid,
  outstanding

vars == <<idx, src, dst, amount, gross, ok, minor, failure, applied, paid, outstanding>>

TypeOk ==
  /\ idx \in 0..(TotalStates - 1)
  /\ src \in {Currencies[i] : i \in 1..NS}
  /\ dst \in {Targets[i] : i \in 1..NT}
  /\ amount \in {Amounts[i] : i \in 1..NA}
  /\ gross \in {Grosses[i] : i \in 1..NG}
  /\ ok \in BOOLEAN
  /\ minor \in -200000..200000
  /\ failure \in {"None", "Malformed"}
  /\ applied \in -200000..200000
  /\ paid \in -200000..200000
  /\ outstanding \in -200000..200000

Init ==
  LET inp == InputAt(0)
      res == ImplConvert(inp.amount, inp.src, inp.dst)
      stl == Settle(res, inp.gross)
  IN /\ idx = 0
     /\ src = inp.src
     /\ dst = inp.dst
     /\ amount = inp.amount
     /\ gross = inp.gross
     /\ ok = res.ok
     /\ minor = res.minor
     /\ failure = res.reason
     /\ applied = stl.applied
     /\ paid = stl.paid
     /\ outstanding = stl.outstanding

Next ==
  LET nxt == (idx + 1) % TotalStates
      inp == InputAt(nxt)
      res == ImplConvert(inp.amount, inp.src, inp.dst)
      stl == Settle(res, inp.gross)
  IN /\ idx' = nxt
     /\ src' = inp.src
     /\ dst' = inp.dst
     /\ amount' = inp.amount
     /\ gross' = inp.gross
     /\ ok' = res.ok
     /\ minor' = res.minor
     /\ failure' = res.reason
     /\ applied' = stl.applied
     /\ paid' = stl.paid
     /\ outstanding' = stl.outstanding

Spec == Init /\ [][Next]_vars

SameCurrencyIdentity ==
  (ImplKnown(src) /\ src = dst /\ amount > 0) =>
    (ok /\ minor = amount /\ failure = "None")

ConvertedPositive == ok => minor > 0

UnknownRejected ==
  (~ImplKnown(src) \/ ~ImplKnown(dst)) =>
    (~ok /\ failure = "Malformed" /\ applied = 0 /\ paid = 0)

ZeroNegativeRejected ==
  (amount <= 0) =>
    (~ok /\ failure = "Malformed")

RoundedToZeroRejected ==
  (ImplKnown(src) /\ ImplKnown(dst) /\ OracleExact(amount, src, dst).minor <= 0) =>
    (~ok /\ failure = "Malformed")

SingleRounding ==
  ok => minor = OracleValue(amount, src, dst).minor

OracleAgreement ==
  ok = OracleValue(amount, src, dst).ok

SettlementConservation == paid + outstanding = gross

PaidBounds == 0 <= paid /\ paid <= gross

AppliedMatches ==
  applied = IF ok THEN (IF minor > gross THEN gross ELSE minor) ELSE 0

FailedNoSettlement ==
  ~ok => (applied = 0 /\ paid = 0 /\ outstanding = gross)

SettlementOracleAgreement ==
  paid = OraclePaid(amount, src, dst, gross)
  /\ outstanding = OracleOutstanding(amount, src, dst, gross)

Inv ==
  /\ TypeOk
  /\ SameCurrencyIdentity
  /\ ConvertedPositive
  /\ UnknownRejected
  /\ ZeroNegativeRejected
  /\ RoundedToZeroRejected
  /\ SingleRounding
  /\ OracleAgreement
  /\ SettlementConservation
  /\ PaidBounds
  /\ AppliedMatches
  /\ FailedNoSettlement
  /\ SettlementOracleAgreement
=============================================================================
