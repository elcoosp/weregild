----------------------- MODULE weregild_money_laws -----------------------
(*
  Protocol-level TLA+ model of the weregild Money addition laws (WER-27).

  Modelled from weregild/money.blood, weregild/currency.blood and SPEC.md:

    - Money.add is same-currency checked minor-unit addition: exact inside
      [IntMin, IntMax], std.Overflow outside it (no wrap, no saturation),
      and a cross-currency add is refused (std.Malformed).
    - Addition is commutative and associative on the bounded domain, zero
      of the currency is the additive identity, and no overflow or currency
      mismatch is accepted.
    - The stored value carries its currency; a result preserves the currency
      of its operands.

  The implementation's i64 bounds are -2^63 and 2^63 - 1, but TLC integers
  are signed 32-bit and cannot hold 2^31; the model therefore uses the 16-bit
  signed boundaries IntMin = -2^15 and IntMax = 2^15 - 1. The range decision
  and boundary shape are identical at either width.

  Finite abstraction:
    currency in {JPY (0 minor units), EUR (2), KWD (3)},
    a, b, c in {IntMin, IntMin+1, -10, -1, 0, 1, 10, IntMax-1, IntMax},
    triples scanned by a deterministic index over every currency and value
    combination.

  Independent exact-addition oracle:
    OracleMin/OracleMax are computed from 2^15 rather than from the
    implementation literals, OracleInRange is a separate range predicate,
    OracleAdd computes the exact same-currency sum and its own Overflow /
    Malformed decision without calling any implementation predicate, and
    OracleZero is the oracle's own additive identity. The OracleWrong flag
    perturbs the expected in-range oracle value so mutant-oracle-non-identity
    proves the oracle is not an identity copy.

  Main config checks:
    TypeOk                      : state domains and bounds
    Commutative                 : a + b = b + a as full result records
    Associative                 : when both parenthesizations are defined
                                  they agree: (a+b)+c = a+(b+c)
    Identity                    : zero + a = a and a + zero = a, zero is 0
    OverflowRefused             : out-of-range exact sum fails Overflow, no value
    Exact                       : in-range exact sum is returned exactly
    CurrencyMismatchRefused     : a cross-currency add fails Malformed
    OracleAgreement             : every add agrees with the independent oracle
    Inv                         : conjunction of the above

  Mutants flip one flag at a time and must fail Inv:
    CommFails                   : addition depends on operand order
    AssocFails                  : addition is not associative
    WrapAccepted                : an out-of-range add wraps and is accepted
    WrongZero                   : the zero value is 1 instead of 0
    BoundaryOffByOne            : the range check accepts IntMin-1 and IntMax+1
    OracleWrong                 : the independent oracle is off by one
    CurrencyMismatchAccepted    : a cross-currency add is accepted
*)
EXTENDS Naturals, Integers, Sequences

CONSTANTS
  CommFails,
  AssocFails,
  WrapAccepted,
  WrongZero,
  BoundaryOffByOne,
  OracleWrong,
  CurrencyMismatchAccepted

IntMin == -32768
IntMax == 32767
TwoN == 65536
ValueBound == 40000

Currencies == <<"JPY", "EUR", "KWD">>
Amounts == <<IntMin, IntMin + 1, -10, -1, 0, 1, 10, IntMax - 1, IntMax>>

NC == Len(Currencies)
NA == Len(Amounts)
TotalStates == NC * NA * NC * NA * NC * NA

InputAt(i) ==
  LET ic1 == i % NC
      ia == (i \div NC) % NA
      ic2 == (i \div (NC * NA)) % NC
      ib == (i \div (NC * NA * NC)) % NA
      ic3 == (i \div (NC * NA * NC * NA)) % NC
      idc == (i \div (NC * NA * NC * NA * NC)) % NA
  IN [curA |-> Currencies[ic1 + 1],
      a |-> Amounts[ia + 1],
      curB |-> Currencies[ic2 + 1],
      b |-> Amounts[ib + 1],
      curC |-> Currencies[ic3 + 1],
      c |-> Amounts[idc + 1]]

(* ---------------- implementation predicates (with mutant flags) --------------- *)

ImplMinorUnits(cur) ==
  CASE cur = "JPY" -> 0
    [] cur = "EUR" -> 2
    [] cur = "KWD" -> 3
    [] OTHER -> 0

ImplZero(cur) ==
  IF WrongZero THEN 1 ELSE 0

ImplInRange(x) == x >= IntMin /\ x <= IntMax

ImplAccepts(x) ==
  IF BoundaryOffByOne
  THEN x >= IntMin - 1 /\ x <= IntMax + 1
  ELSE ImplInRange(x)

ImplWrap(x) == ((x - IntMin) % TwoN) + IntMin

ImplFail(cur, reason) ==
  [ok |-> FALSE, value |-> 0, cur |-> cur, reason |-> reason]

ImplAdd(curA, x, curB, y) ==
  IF curA /= curB
  THEN IF CurrencyMismatchAccepted
       THEN [ok |-> TRUE, value |-> x + y, cur |-> curA, reason |-> "None"]
       ELSE ImplFail(curA, "Malformed")
  ELSE
    LET exact == x + y
        result ==
          IF CommFails /\ x < y THEN exact + 1
          ELSE IF AssocFails /\ x < 0 /\ y > 0 THEN exact + 1
          ELSE exact
    IN IF WrapAccepted /\ ~ImplAccepts(result)
       THEN [ok |-> TRUE, value |-> ImplWrap(result), cur |-> curA, reason |-> "None"]
       ELSE IF ImplAccepts(result)
            THEN [ok |-> TRUE, value |-> result, cur |-> curA, reason |-> "None"]
            ELSE ImplFail(curA, "Overflow")

(* ---------------- independent exact-addition oracle ---------------- *)

OraclePow2 == 32768
OracleMin == 0 - OraclePow2
OracleMax == OraclePow2 - 1

OracleInRange(x) == x >= OracleMin /\ x <= OracleMax

OracleZero(cur) == 0

OracleExpected(x) == IF OracleWrong THEN x + 1 ELSE x

OracleAdd(curA, x, curB, y) ==
  IF curA /= curB
  THEN [ok |-> FALSE, value |-> 0, cur |-> curA, reason |-> "Malformed"]
  ELSE LET exact == x + y
       IN IF OracleInRange(exact)
          THEN [ok |-> TRUE, value |-> OracleExpected(exact), cur |-> curA, reason |-> "None"]
          ELSE [ok |-> FALSE, value |-> 0, cur |-> curA, reason |-> "Overflow"]

(* ---------------- state ---------------- *)

VARIABLES
  idx,
  curA,
  a,
  curB,
  b,
  curC,
  c,
  ab,
  ba,
  bc,
  lhs,
  rhs,
  zeroA,
  addLeftZero,
  addRightZero

vars == <<idx, curA, a, curB, b, curC, c,
          ab, ba, bc, lhs, rhs, zeroA, addLeftZero, addRightZero>>

Apply(inp) ==
  LET ab1 == ImplAdd(inp.curA, inp.a, inp.curB, inp.b)
      ba1 == ImplAdd(inp.curB, inp.b, inp.curA, inp.a)
      bc1 == ImplAdd(inp.curB, inp.b, inp.curC, inp.c)
      lhs1 == IF ab1.ok
              THEN ImplAdd(ab1.cur, ab1.value, inp.curC, inp.c)
              ELSE ImplFail(inp.curA, ab1.reason)
      rhs1 == IF bc1.ok
              THEN ImplAdd(inp.curA, inp.a, bc1.cur, bc1.value)
              ELSE ImplFail(inp.curA, bc1.reason)
      z == ImplZero(inp.curA)
  IN [ab |-> ab1,
      ba |-> ba1,
      bc |-> bc1,
      lhs |-> lhs1,
      rhs |-> rhs1,
      zeroA |-> z,
      addLeftZero |-> ImplAdd(inp.curA, z, inp.curA, inp.a),
      addRightZero |-> ImplAdd(inp.curA, inp.a, inp.curA, z)]

ResultOk(r) ==
  /\ r.ok \in BOOLEAN
  /\ r.value \in -ValueBound..ValueBound
  /\ r.cur \in {Currencies[j] : j \in 1..NC}
  /\ r.reason \in {"None", "Overflow", "Malformed"}

TypeOk ==
  /\ idx \in 0..(TotalStates - 1)
  /\ curA \in {Currencies[j] : j \in 1..NC}
  /\ a \in {Amounts[j] : j \in 1..NA}
  /\ curB \in {Currencies[j] : j \in 1..NC}
  /\ b \in {Amounts[j] : j \in 1..NA}
  /\ curC \in {Currencies[j] : j \in 1..NC}
  /\ c \in {Amounts[j] : j \in 1..NA}
  /\ ResultOk(ab)
  /\ ResultOk(ba)
  /\ ResultOk(bc)
  /\ ResultOk(lhs)
  /\ ResultOk(rhs)
  /\ zeroA \in -ValueBound..ValueBound
  /\ ResultOk(addLeftZero)
  /\ ResultOk(addRightZero)

Init ==
  LET inp == InputAt(0)
      s == Apply(inp)
  IN /\ idx = 0
     /\ curA = inp.curA
     /\ a = inp.a
     /\ curB = inp.curB
     /\ b = inp.b
     /\ curC = inp.curC
     /\ c = inp.c
     /\ ab = s.ab
     /\ ba = s.ba
     /\ bc = s.bc
     /\ lhs = s.lhs
     /\ rhs = s.rhs
     /\ zeroA = s.zeroA
     /\ addLeftZero = s.addLeftZero
     /\ addRightZero = s.addRightZero

Next ==
  LET nxt == (idx + 1) % TotalStates
      inp == InputAt(nxt)
      s == Apply(inp)
  IN /\ idx' = nxt
     /\ curA' = inp.curA
     /\ a' = inp.a
     /\ curB' = inp.curB
     /\ b' = inp.b
     /\ curC' = inp.curC
     /\ c' = inp.c
     /\ ab' = s.ab
     /\ ba' = s.ba
     /\ bc' = s.bc
     /\ lhs' = s.lhs
     /\ rhs' = s.rhs
     /\ zeroA' = s.zeroA
     /\ addLeftZero' = s.addLeftZero
     /\ addRightZero' = s.addRightZero

Spec == Init /\ [][Next]_vars

(* ---------------- invariants ---------------- *)

Commutative ==
  /\ ab.ok = ba.ok
  /\ ab.reason = ba.reason
  /\ (ab.ok => (ab.value = ba.value /\ ab.cur = ba.cur))

Associative ==
  (lhs.ok /\ rhs.ok) => (lhs.value = rhs.value /\ lhs.cur = rhs.cur)

Identity ==
  /\ zeroA = OracleZero(curA)
  /\ addLeftZero.ok
  /\ addLeftZero.value = a
  /\ addLeftZero.cur = curA
  /\ addRightZero.ok
  /\ addRightZero.value = a
  /\ addRightZero.cur = curA

OverflowRefused ==
  (curA = curB /\ (a + b < IntMin \/ a + b > IntMax)) =>
    (~ab.ok /\ ab.reason = "Overflow" /\ ab.value = 0)

Exact ==
  (curA = curB /\ a + b >= IntMin /\ a + b <= IntMax) =>
    (ab.ok /\ ab.value = a + b /\ ab.cur = curA)

CurrencyMismatchRefused ==
  (curA /= curB) => (~ab.ok /\ ab.reason = "Malformed")

OracleAgreement ==
  ab = OracleAdd(curA, a, curB, b)

Inv ==
  /\ TypeOk
  /\ Commutative
  /\ Associative
  /\ Identity
  /\ OverflowRefused
  /\ Exact
  /\ CurrencyMismatchRefused
  /\ OracleAgreement
=============================================================================
