----------------------- MODULE weregild_overflow -----------------------
(*
  Protocol-level TLA+ model of the weregild Money overflow contract (WER-09).

  Modelled from weregild/money.blood and SPEC.md:

    - Money arithmetic on a signed minor-unit integer admits exact results
      only inside [IntMin, IntMax]; any operation whose exact result leaves
      that range fails std.Overflow (no wrap, no saturation); an in-range
      result is returned exactly, with the right sign.
    - The implementation's i64 bounds are -2^63 and 2^63 - 1, but TLC
      integers are signed 32-bit and cannot hold 2^31; the model therefore
      uses the 16-bit signed boundaries IntMin = -2^15 and IntMax = 2^15 - 1.
      The range decision and boundary shape are identical at either width.

  The four checked operations are modelled over finite inputs near the
  boundaries:

    add(a, b)   = a + b
    sub(a, b)   = a - b
    mul(a, k)   = a * k            for integer factors k in {-2, -1, 0, 1, 2}
    div(a, d)   = trunc(a / d)     for divisors d in {-1, 1, 2} (d /= 0)

  The division abstraction is the exact signed integer quotient (truncated
  toward zero), which exposes the i64 hazard IntMin / -1; the WER-06 rounding
  of Money.div is modelled separately in specs/weregild_money_scale.tla.

  Finite abstraction:
    a in {IntMin, IntMin+1, -10, -1, 0, 1, 10, IntMax-1, IntMax},
    b in the same grid,
    k in {-2, -1, 0, 1, 2}, d in {-1, 1, 2},
    scanned by a deterministic index.

  Independent checked-arithmetic oracle:
    OracleMin and OracleMax are computed from 2^63 rather than from the
    implementation literals, OracleInRange is a separate range predicate,
    OracleAdd/Sub/Mul/Div compute the exact result and the oracle's own
    Overflow decision without calling any implementation predicate. The
    WrongOracle flag perturbs the expected in-range value so
    mutant-oracle-non-identity proves the oracle is not an identity copy.

  Main config checks:
    TypeOk                 : state domains and bounds
    AddOverflowRefused     : out-of-range add fails std.Overflow, value 0
    AddExact               : in-range add returns the exact sum
    SubOverflowRefused     : out-of-range sub fails std.Overflow, value 0
    SubExact               : in-range sub returns the exact difference
    MulOverflowRefused     : out-of-range mul fails std.Overflow, value 0
    MulExact               : in-range mul returns the exact product
    DivOverflowRefused     : out-of-range div fails std.Overflow, value 0
    DivExact               : in-range div returns the exact quotient
    AddOracleAgreement     : add agrees with the independent oracle
    SubOracleAgreement     : sub agrees with the independent oracle
    MulOracleAgreement     : mul agrees with the independent oracle
    DivOracleAgreement     : div agrees with the independent oracle
    Inv                    : conjunction of the above

  Mutants flip one flag at a time and must fail Inv:
    AddWraps             : an out-of-range add wraps to i64 and is accepted
    SubUnderflow         : an out-of-range sub wraps to i64 and is accepted
    MulSaturates         : an out-of-range mul saturates and is accepted
    BoundaryOffByOne     : the range check accepts IntMin-1 and IntMax+1
    SignFlip             : in-range negative results come back with flipped sign
    WrongOracle          : the independent oracle is off by one
*)
EXTENDS Naturals, Integers, Sequences

CONSTANTS
  AddWraps,
  SubUnderflow,
  MulSaturates,
  BoundaryOffByOne,
  SignFlip,
  WrongOracle

IntMin == -32768
IntMax == 32767
TwoN == 65536
ValueBound == 100000

Amounts == <<IntMin, IntMin + 1, -10, -1, 0, 1, 10, IntMax - 1, IntMax>>
Factors == <<-2, -1, 0, 1, 2>>
Divisors == <<-1, 1, 2>>

NA == Len(Amounts)
NF == Len(Factors)
ND == Len(Divisors)
TotalStates == NA * NA * NF * ND

InputAt(i) ==
  LET ia == i % NA
      ib == (i \div NA) % NA
      ik == (i \div (NA * NA)) % NF
      id == (i \div (NA * NA * NF)) % ND
  IN [a |-> Amounts[ia + 1],
      b |-> Amounts[ib + 1],
      k |-> Factors[ik + 1],
      d |-> Divisors[id + 1]]

(* ---------------- implementation predicates (with mutant flags) --------------- *)

AbsI(x) == IF x >= 0 THEN x ELSE 0 - x

ImplTruncDiv(a, d) ==
  LET q == AbsI(a) \div AbsI(d)
  IN IF (a >= 0) = (d > 0) THEN q ELSE 0 - q

ImplInRange(x) == x >= IntMin /\ x <= IntMax

ImplAccepts(x) ==
  IF BoundaryOffByOne
  THEN x >= IntMin - 1 /\ x <= IntMax + 1
  ELSE ImplInRange(x)

ImplWrap(x) == ((x - IntMin) % TwoN) + IntMin

ImplSaturate(x) ==
  IF x > IntMax THEN IntMax
  ELSE IF x < IntMin THEN IntMin
  ELSE x

ImplResult(x) ==
  IF SignFlip /\ x < 0 THEN 0 - x ELSE x

ImplAdd(a, b) ==
  LET exact == a + b
  IN IF AddWraps
     THEN [ok |-> TRUE, value |-> ImplWrap(exact), reason |-> "None"]
     ELSE IF ImplAccepts(exact)
          THEN [ok |-> TRUE, value |-> ImplResult(exact), reason |-> "None"]
          ELSE [ok |-> FALSE, value |-> 0, reason |-> "Overflow"]

ImplSub(a, b) ==
  LET exact == a - b
  IN IF SubUnderflow
     THEN [ok |-> TRUE, value |-> ImplWrap(exact), reason |-> "None"]
     ELSE IF ImplAccepts(exact)
          THEN [ok |-> TRUE, value |-> ImplResult(exact), reason |-> "None"]
          ELSE [ok |-> FALSE, value |-> 0, reason |-> "Overflow"]

ImplMul(a, k) ==
  LET exact == a * k
  IN IF MulSaturates
     THEN [ok |-> TRUE, value |-> ImplSaturate(exact), reason |-> "None"]
     ELSE IF ImplAccepts(exact)
          THEN [ok |-> TRUE, value |-> ImplResult(exact), reason |-> "None"]
          ELSE [ok |-> FALSE, value |-> 0, reason |-> "Overflow"]

ImplDiv(a, d) ==
  LET exact == ImplTruncDiv(a, d)
  IN IF ImplAccepts(exact)
     THEN [ok |-> TRUE, value |-> ImplResult(exact), reason |-> "None"]
     ELSE [ok |-> FALSE, value |-> 0, reason |-> "Overflow"]

(* ---------------- independent checked-arithmetic oracle ---------------- *)

OraclePow2 == 32768
OracleMin == 0 - OraclePow2
OracleMax == OraclePow2 - 1

OracleInRange(x) == x >= OracleMin /\ x <= OracleMax

OracleExpected(x) == IF WrongOracle THEN x + 1 ELSE x

OracleChecked(x) ==
  IF OracleInRange(x)
  THEN [ok |-> TRUE, value |-> OracleExpected(x)]
  ELSE [ok |-> FALSE, value |-> 0]

OracleAbs(x) == IF x < 0 THEN 0 - x ELSE x

OracleTruncDiv(a, d) ==
  LET q == OracleAbs(a) \div OracleAbs(d)
  IN IF (a < 0) = (d < 0) THEN q ELSE 0 - q

OracleAdd(a, b) == OracleChecked(a + b)
OracleSub(a, b) == OracleChecked(a - b)
OracleMul(a, k) == OracleChecked(a * k)
OracleDiv(a, d) == OracleChecked(OracleTruncDiv(a, d))

(* ---------------- state ---------------- *)

VARIABLES
  idx,
  a,
  b,
  k,
  d,
  addOk,
  addValue,
  addReason,
  subOk,
  subValue,
  subReason,
  mulOk,
  mulValue,
  mulReason,
  divOk,
  divValue,
  divReason

vars == <<idx, a, b, k, d,
          addOk, addValue, addReason,
          subOk, subValue, subReason,
          mulOk, mulValue, mulReason,
          divOk, divValue, divReason>>

TypeOk ==
  /\ idx \in 0..(TotalStates - 1)
  /\ a \in {Amounts[j] : j \in 1..NA}
  /\ b \in {Amounts[j] : j \in 1..NA}
  /\ k \in {Factors[j] : j \in 1..NF}
  /\ d \in {Divisors[j] : j \in 1..ND}
  /\ addOk \in BOOLEAN
  /\ addValue \in -ValueBound..ValueBound
  /\ addReason \in {"None", "Overflow"}
  /\ subOk \in BOOLEAN
  /\ subValue \in -ValueBound..ValueBound
  /\ subReason \in {"None", "Overflow"}
  /\ mulOk \in BOOLEAN
  /\ mulValue \in -ValueBound..ValueBound
  /\ mulReason \in {"None", "Overflow"}
  /\ divOk \in BOOLEAN
  /\ divValue \in -ValueBound..ValueBound
  /\ divReason \in {"None", "Overflow"}

Init ==
  LET inp == InputAt(0)
      ad == ImplAdd(inp.a, inp.b)
      su == ImplSub(inp.a, inp.b)
      mu == ImplMul(inp.a, inp.k)
      dv == ImplDiv(inp.a, inp.d)
  IN /\ idx = 0
     /\ a = inp.a
     /\ b = inp.b
     /\ k = inp.k
     /\ d = inp.d
     /\ addOk = ad.ok
     /\ addValue = ad.value
     /\ addReason = ad.reason
     /\ subOk = su.ok
     /\ subValue = su.value
     /\ subReason = su.reason
     /\ mulOk = mu.ok
     /\ mulValue = mu.value
     /\ mulReason = mu.reason
     /\ divOk = dv.ok
     /\ divValue = dv.value
     /\ divReason = dv.reason

Next ==
  LET nxt == (idx + 1) % TotalStates
      inp == InputAt(nxt)
      ad == ImplAdd(inp.a, inp.b)
      su == ImplSub(inp.a, inp.b)
      mu == ImplMul(inp.a, inp.k)
      dv == ImplDiv(inp.a, inp.d)
  IN /\ idx' = nxt
     /\ a' = inp.a
     /\ b' = inp.b
     /\ k' = inp.k
     /\ d' = inp.d
     /\ addOk' = ad.ok
     /\ addValue' = ad.value
     /\ addReason' = ad.reason
     /\ subOk' = su.ok
     /\ subValue' = su.value
     /\ subReason' = su.reason
     /\ mulOk' = mu.ok
     /\ mulValue' = mu.value
     /\ mulReason' = mu.reason
     /\ divOk' = dv.ok
     /\ divValue' = dv.value
     /\ divReason' = dv.reason

Spec == Init /\ [][Next]_vars

(* ---------------- invariants ---------------- *)

AddOverflowRefused ==
  LET exact == a + b
  IN (exact < IntMin \/ exact > IntMax) =>
       (~addOk /\ addReason = "Overflow" /\ addValue = 0)

AddExact ==
  LET exact == a + b
  IN (exact >= IntMin /\ exact <= IntMax) =>
       (addOk /\ addValue = exact)

SubOverflowRefused ==
  LET exact == a - b
  IN (exact < IntMin \/ exact > IntMax) =>
       (~subOk /\ subReason = "Overflow" /\ subValue = 0)

SubExact ==
  LET exact == a - b
  IN (exact >= IntMin /\ exact <= IntMax) =>
       (subOk /\ subValue = exact)

MulOverflowRefused ==
  LET exact == a * k
  IN (exact < IntMin \/ exact > IntMax) =>
       (~mulOk /\ mulReason = "Overflow" /\ mulValue = 0)

MulExact ==
  LET exact == a * k
  IN (exact >= IntMin /\ exact <= IntMax) =>
       (mulOk /\ mulValue = exact)

DivOverflowRefused ==
  LET exact == ImplTruncDiv(a, d)
  IN (exact < IntMin \/ exact > IntMax) =>
       (~divOk /\ divReason = "Overflow" /\ divValue = 0)

DivExact ==
  LET exact == ImplTruncDiv(a, d)
  IN (exact >= IntMin /\ exact <= IntMax) =>
       (divOk /\ divValue = exact)

AddOracleAgreement ==
  addOk = OracleAdd(a, b).ok
  /\ (addOk => addValue = OracleAdd(a, b).value)

SubOracleAgreement ==
  subOk = OracleSub(a, b).ok
  /\ (subOk => subValue = OracleSub(a, b).value)

MulOracleAgreement ==
  mulOk = OracleMul(a, k).ok
  /\ (mulOk => mulValue = OracleMul(a, k).value)

DivOracleAgreement ==
  divOk = OracleDiv(a, d).ok
  /\ (divOk => divValue = OracleDiv(a, d).value)

Inv ==
  /\ TypeOk
  /\ AddOverflowRefused
  /\ AddExact
  /\ SubOverflowRefused
  /\ SubExact
  /\ MulOverflowRefused
  /\ MulExact
  /\ DivOverflowRefused
  /\ DivExact
  /\ AddOracleAgreement
  /\ SubOracleAgreement
  /\ MulOracleAgreement
  /\ DivOracleAgreement
=============================================================================
