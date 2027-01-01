----------------------- MODULE weregild_currency_separation -----------------------
(*
  Protocol-level TLA+ model of weregild currency separation (WER-03).

  Modelled from weregild/money.blood and weregild/currency.blood:

    - Money<C> is a handle whose currency type is part of its type: the call
      site can only pass two handles of the same C to add, sub or compare, and
      mul/div keep the currency of their operand;
    - a typed handle records (cur, minor): the currency tag and the minor-unit
      amount carried by the handle;
    - add, sub, mul, div and compare over two handles of different currency
      types are refused as a type mismatch, with no implicit conversion and no
      explicit conversion smuggled into the Money arithmetic surface;
    - an accepted result carries the currency type of its operand.

  Finite abstraction:
    currency in {USD, EUR, JPY}, minor amount in {1, 2, 3, 5}, a second
    currency in {USD, EUR, JPY}, a second amount in the same grid, operation
    in {add, sub, mul, div, compare}, scanned by a deterministic index
    (720 inputs).

  Independent currency-type oracle (never calls the implementation predicates):
    OracleTypesMatch decides whether two handles share a currency type,
    OracleValue holds its own value-op table, and OracleOp computes the exact
    acceptance, result type and result amount for the operation. The
    WrongOracle flag perturbs the oracle result so the mutant proves the oracle
    is not an identity copy of the implementation.

  Main config checks:
    TypeOk                       : state domains and bounds
    SameCurrencyOpValid          : a same-currency operation is accepted with
                                   reason "None"
    CrossCurrencyOpRefused       : every different-currency operation (add,
                                   sub, mul, div, compare) is refused typed
                                   with reason "TypeMismatch" and adds nothing
    CompareMismatchRefused       : a cross-currency compare is refused
    ResultTypeEqualsOperand      : an accepted result carries the operand type
    NoExplicitConversion         : an accepted operation never crosses types
                                   (no conversion smuggled into Money)
    SameCurrencyValueExact       : same-currency results are exact minor values
    OracleAgreement              : acceptance, result type and result amount
                                   agree with the independent oracle
    Inv                          : conjunction of the above

  Mutants flip one flag at a time and must fail:
    CrossCurrencyAddAccepted     : a cross-currency add is accepted
    SubAcceptsMismatch           : a cross-currency sub is accepted
    CompareMismatchAccepted      : a cross-currency compare is accepted
    ResultWrongCurrency          : an accepted result carries USD instead of
                                   the operand currency
    ConversionAccepted           : a cross-currency operation silently converts
                                   the second handle and is accepted
    WrongOracle                  : the independent oracle amount is off by one
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  CrossCurrencyAddAccepted,
  SubAcceptsMismatch,
  CompareMismatchAccepted,
  ResultWrongCurrency,
  ConversionAccepted,
  WrongOracle

Currencies == <<"USD", "EUR", "JPY">>
Amounts == <<1, 2, 3, 5>>
Operations == <<"add", "sub", "mul", "div", "compare">>

NC == Len(Currencies)
NA == Len(Amounts)
NO == Len(Operations)
TotalStates == NC * NA * NC * NA * NO

InputAt(i) ==
  LET ic == i % NC
      ia == (i \div NC) % NA
      ic2 == (i \div (NC * NA)) % NC
      ib == (i \div (NC * NA * NC)) % NA
      io == (i \div (NC * NA * NC * NA)) % NO
  IN [curA |-> Currencies[ic + 1],
      minorA |-> Amounts[ia + 1],
      curB |-> Currencies[ic2 + 1],
      minorB |-> Amounts[ib + 1],
      op |-> Operations[io + 1]]

(* ---------------- implementation: typed handles and Money operations ------- *)

ImplValue(op, a, b) ==
  CASE op = "add" -> a + b
    [] op = "sub" -> a - b
    [] op = "mul" -> a * b
    [] op = "div" -> a \div b
    [] op = "compare" -> IF a < b THEN -1 ELSE IF a = b THEN 0 ELSE 1
    [] OTHER -> 0

ImplRate(c) ==
  CASE c = "USD" -> 1
    [] c = "EUR" -> 2
    [] c = "JPY" -> 100
    [] OTHER -> 1

ImplConvert(cA, cB, b) == (b * ImplRate(cB)) \div ImplRate(cA)

ImplOp(op, cA, a, cB, b) ==
  IF cA /= cB
  THEN IF CrossCurrencyAddAccepted /\ op = "add"
       THEN [ok |-> TRUE, cur |-> cA, minor |-> ImplValue(op, a, b), reason |-> "None"]
       ELSE IF SubAcceptsMismatch /\ op = "sub"
       THEN [ok |-> TRUE, cur |-> cA, minor |-> ImplValue(op, a, b), reason |-> "None"]
       ELSE IF CompareMismatchAccepted /\ op = "compare"
       THEN [ok |-> TRUE, cur |-> cA, minor |-> ImplValue(op, a, b), reason |-> "None"]
       ELSE IF ConversionAccepted
       THEN [ok |-> TRUE, cur |-> cA,
             minor |-> ImplValue(op, a, ImplConvert(cA, cB, b)), reason |-> "None"]
       ELSE [ok |-> FALSE, cur |-> cA, minor |-> 0, reason |-> "TypeMismatch"]
  ELSE LET res == ImplValue(op, a, b)
           resCur == IF ResultWrongCurrency THEN "USD" ELSE cA
       IN [ok |-> TRUE, cur |-> resCur, minor |-> res, reason |-> "None"]

(* ---------------- independent currency-type oracle ---------------- *)

OracleTypesMatch(cA, cB) == cA = cB

OracleValue(op, a, b) ==
  IF op = "add" THEN a + b
  ELSE IF op = "sub" THEN a - b
  ELSE IF op = "mul" THEN a * b
  ELSE IF op = "div" THEN a \div b
  ELSE IF op = "compare" THEN (IF a < b THEN -1 ELSE IF a = b THEN 0 ELSE 1)
  ELSE 0

OracleOp(op, cA, a, cB, b) ==
  IF ~OracleTypesMatch(cA, cB)
  THEN [ok |-> FALSE, cur |-> cA, minor |-> 0]
  ELSE LET v == OracleValue(op, a, b)
       IN IF WrongOracle
          THEN [ok |-> TRUE, cur |-> cA, minor |-> v + 1]
          ELSE [ok |-> TRUE, cur |-> cA, minor |-> v]

(* ---------------- state ---------------- *)

VARIABLES
  idx,
  curA,
  minorA,
  curB,
  minorB,
  op,
  ok,
  resCur,
  resMinor,
  resReason

vars == <<idx, curA, minorA, curB, minorB, op, ok, resCur, resMinor, resReason>>

TypeOk ==
  /\ idx \in 0..(TotalStates - 1)
  /\ curA \in {Currencies[j] : j \in 1..NC}
  /\ minorA \in {Amounts[j] : j \in 1..NA}
  /\ curB \in {Currencies[j] : j \in 1..NC}
  /\ minorB \in {Amounts[j] : j \in 1..NA}
  /\ op \in {Operations[j] : j \in 1..NO}
  /\ ok \in BOOLEAN
  /\ resCur \in {Currencies[j] : j \in 1..NC}
  /\ resMinor \in -100..100
  /\ resReason \in {"None", "TypeMismatch"}

Init ==
  LET inp == InputAt(0)
      r == ImplOp(inp.op, inp.curA, inp.minorA, inp.curB, inp.minorB)
  IN /\ idx = 0
     /\ curA = inp.curA
     /\ minorA = inp.minorA
     /\ curB = inp.curB
     /\ minorB = inp.minorB
     /\ op = inp.op
     /\ ok = r.ok
     /\ resCur = r.cur
     /\ resMinor = r.minor
     /\ resReason = r.reason

Next ==
  LET nxt == (idx + 1) % TotalStates
      inp == InputAt(nxt)
      r == ImplOp(inp.op, inp.curA, inp.minorA, inp.curB, inp.minorB)
  IN /\ idx' = nxt
     /\ curA' = inp.curA
     /\ minorA' = inp.minorA
     /\ curB' = inp.curB
     /\ minorB' = inp.minorB
     /\ op' = inp.op
     /\ ok' = r.ok
     /\ resCur' = r.cur
     /\ resMinor' = r.minor
     /\ resReason' = r.reason

Spec == Init /\ [][Next]_vars

(* ---------------- invariants ---------------- *)

SameCurrencyOpValid ==
  (curA = curB) => (ok /\ resReason = "None")

CrossCurrencyOpRefused ==
  (curA /= curB) => (~ok /\ resReason = "TypeMismatch" /\ resMinor = 0)

CompareMismatchRefused ==
  (op = "compare" /\ curA /= curB) => (~ok /\ resReason = "TypeMismatch")

ResultTypeEqualsOperand ==
  ok => resCur = curA

NoExplicitConversion ==
  ok => (curA = curB /\ resCur = curA)

SameCurrencyValueExact ==
  (curA = curB) =>
    (resCur = curA /\ resMinor = OracleOp(op, curA, minorA, curB, minorB).minor)

OracleAgreement ==
  ok = OracleOp(op, curA, minorA, curB, minorB).ok
  /\ (ok =>
      (resCur = OracleOp(op, curA, minorA, curB, minorB).cur
       /\ resMinor = OracleOp(op, curA, minorA, curB, minorB).minor))

Inv ==
  /\ TypeOk
  /\ SameCurrencyOpValid
  /\ CrossCurrencyOpRefused
  /\ CompareMismatchRefused
  /\ ResultTypeEqualsOperand
  /\ NoExplicitConversion
  /\ SameCurrencyValueExact
  /\ OracleAgreement
=============================================================================
