----------------------- MODULE weregild_alloc_free -----------------------
(*
  Protocol-level TLA+ model of the weregild allocation-free hot path (WER-20).

  Modelled from weregild/money.blood, weregild/tax.blood,
  weregild.bench/budget_tests.blood and weregild/money_edge_tests.blood:

    - Money.add, Money.sub, Money.mul, Money.div, Money.compare and tax_on
      run on stack-resident values and perform zero heap allocations
      (@budget(max_heap_allocs: 0));
    - Money.add takes a signed-magnitude fast path when both operands are
      64-bit mantissas at the currency minor-unit scale: the sum, the zero
      cancellation a + (-a) = 0 and the opposite-sign difference all stay
      on the fast path with no allocation;
    - an result outside [IntMin, IntMax] fails std.Overflow; a zero divisor
      fails std.DivByZero; Money.mul and Money.div and tax_on round once
      half-even into the currency's minor unit (tax_on =
      round_half_even(net * bps / 10000));
    - compare returns the ordering (-1, 0, 1) in the operand currency.

  Finite abstraction:
    currency in {JPY (0), EUR (2), KWD (3)},
    amount in {IntMin, -100, -10, -1, 0, 1, 10, 100, IntMax},
    quantity in {0, 1, 1/2, 3/2, 5/2, -1} for mul and divisor in
    {0, 1, 1/2, 2, 3/2, 5} for div, VAT rate in {0, 550, 1999, 2000, 10000}
    bps, scanned by a deterministic index over the six operation grids.

  Each result record carries ok, value, reason and the heap allocation count.
  The allocation count is 0 on every reachable fast-path branch; the
  allocation mutants move a single branch to 1 (zero-sum add, overflow sub,
  half-tie mul, zero-divisor div, equal compare, zero-rate tax).

  Independent oracle (never calls the implementation predicates):
    OracleMin/OracleMax are computed from 2^15, OracleRound is a separate
    half-even magnitude rounding, and OracleAdd/Sub/Mul/Div/Cmp/Tax compute
    ok/value/reason/allocs from their own tables. OracleAllocs returns 0 for
    the hot path; the WrongOracle flag perturbs it to 1 so
    mutant-oracle-non-identity proves the oracle is not an identity copy.

  Main config checks:
    TypeOk                : state domains and bounds
    ZeroAllocs            : add, sub, mul, div, compare and tax_on each
                            report zero heap allocations
    AddExact              : add agrees with the exact sum / Overflow decision
    SubExact              : sub agrees with the exact difference
    MulExact              : mul agrees with half-even rounded product
    DivExact              : div agrees with half-even rounded quotient
    CmpExact              : compare returns -1, 0 or 1 by value
    TaxExact              : tax_on agrees with half-even net*bps/10000
    DivByZeroRefused      : a zero divisor fails DivByZero and returns 0
    TaxZeroRate           : a zero bps rate returns exactly zero tax
    OracleAgreement       : every result equals the independent oracle
    Inv                   : conjunction of the above

  Mutants flip one flag at a time and must fail Inv:
    AddAllocs             : add allocates on the a+b = 0 cancellation branch
    SubAllocs             : sub allocates on the overflow branch
    MulAllocs             : mul allocates on an exact half tie
    DivAllocs             : div allocates on the zero-divisor branch
    CmpAllocs             : compare allocates when the operands are equal
    TaxAllocs             : tax_on allocates when the rate is zero
    MulTieWrong           : a half tie rounds away from zero instead of even
    TaxScaleWrong         : tax_on divides by 100 (percent) instead of 10000
    DivZeroAccepted       : a zero divisor is accepted with value 0
    WrongOracle           : the independent oracle reports one allocation
*)
EXTENDS Naturals, Integers, Sequences

CONSTANTS
  AddAllocs,
  SubAllocs,
  MulAllocs,
  DivAllocs,
  CmpAllocs,
  TaxAllocs,
  MulTieWrong,
  TaxScaleWrong,
  DivZeroAccepted,
  WrongOracle

IntMin == -32768
IntMax == 32767
ValueBound == 200000

Currencies == <<"JPY", "EUR", "KWD">>
Amounts == <<IntMin, -100, -10, -1, 0, 1, 10, 100, IntMax>>
Rates == <<0, 550, 1999, 2000, 10000>>

(* quantity q = qn/qd with qd > 0 *)
Quants ==
  <<[qn |-> 0, qd |-> 1], [qn |-> 1, qd |-> 1], [qn |-> 1, qd |-> 2],
    [qn |-> 3, qd |-> 2], [qn |-> 5, qd |-> 2], [qn |-> -1, qd |-> 1]>>
Divisors ==
  <<[qn |-> 0, qd |-> 1], [qn |-> 1, qd |-> 1], [qn |-> 1, qd |-> 2],
    [qn |-> 2, qd |-> 1], [qn |-> 3, qd |-> 2], [qn |-> 5, qd |-> 1]>>

NC == Len(Currencies)
NA == Len(Amounts)
NQ == Len(Quants)
NDv == Len(Divisors)
NR == Len(Rates)

NAdd == NC * NA * NA
NSub == NC * NA * NA
NMul == NC * NA * NQ
NDiv == NC * NA * NDv
NCmp == NC * NA * NA
NTax == NC * NA * NR
TotalStates == NAdd + NSub + NMul + NDiv + NCmp + NTax

InputAt(i) ==
  IF i < NAdd
  THEN LET ic == i % NC
           ia == (i \div NC) % NA
           ib == i \div (NC * NA)
       IN [cur |-> Currencies[ic + 1],
           a |-> Amounts[ia + 1], b |-> Amounts[ib + 1],
           qn |-> 1, qd |-> 1, bps |-> 0]
  ELSE IF i < NAdd + NSub
  THEN LET k == i - NAdd
           ic == k % NC
           ia == (k \div NC) % NA
           ib == k \div (NC * NA)
       IN [cur |-> Currencies[ic + 1],
           a |-> Amounts[ia + 1], b |-> Amounts[ib + 1],
           qn |-> 1, qd |-> 1, bps |-> 0]
  ELSE IF i < NAdd + NSub + NMul
  THEN LET k == i - NAdd - NSub
           ic == k % NC
           ia == (k \div NC) % NA
           iq == k \div (NC * NA)
       IN [cur |-> Currencies[ic + 1],
           a |-> Amounts[ia + 1], b |-> 0,
           qn |-> Quants[iq + 1].qn, qd |-> Quants[iq + 1].qd, bps |-> 0]
  ELSE IF i < NAdd + NSub + NMul + NDiv
  THEN LET k == i - NAdd - NSub - NMul
           ic == k % NC
           ia == (k \div NC) % NA
           id == k \div (NC * NA)
       IN [cur |-> Currencies[ic + 1],
           a |-> Amounts[ia + 1], b |-> 0,
           qn |-> Divisors[id + 1].qn, qd |-> Divisors[id + 1].qd, bps |-> 0]
  ELSE IF i < NAdd + NSub + NMul + NDiv + NCmp
  THEN LET k == i - NAdd - NSub - NMul - NDiv
           ic == k % NC
           ia == (k \div NC) % NA
           ib == k \div (NC * NA)
       IN [cur |-> Currencies[ic + 1],
           a |-> Amounts[ia + 1], b |-> Amounts[ib + 1],
           qn |-> 1, qd |-> 1, bps |-> 0]
  ELSE LET k == i - NAdd - NSub - NMul - NDiv - NCmp
           ic == k % NC
           ia == (k \div NC) % NA
           ir == k \div (NC * NA)
       IN [cur |-> Currencies[ic + 1],
           a |-> Amounts[ia + 1], b |-> 0,
           qn |-> 1, qd |-> 1, bps |-> Rates[ir + 1]]

(* ---------------- implementation predicates (with mutant flags) --------------- *)

AbsI(x) == IF x >= 0 THEN x ELSE 0 - x

(* half-even magnitude rounding of num/den (den > 0) *)
RoundMag(num, den, tieAway) ==
  LET neg == num < 0
      M == IF neg THEN -num ELSE num
      q == M \div den
      r == M - q * den
      tie == 2 * r = den
      inc == 2 * r > den \/ (tie /\ (tieAway \/ q % 2 = 1))
      mag == q + (IF inc THEN 1 ELSE 0)
  IN IF mag = 0 THEN 0 ELSE IF neg THEN -mag ELSE mag

ImplInRange(x) == x >= IntMin /\ x <= IntMax

ImplAdd(cur, a, b) ==
  LET s == a + b
      alloc == IF AddAllocs /\ s = 0 THEN 1 ELSE 0
  IN IF ImplInRange(s)
     THEN [ok |-> TRUE, value |-> s, reason |-> "None", allocs |-> alloc]
     ELSE [ok |-> FALSE, value |-> 0, reason |-> "Overflow", allocs |-> alloc]

ImplSub(cur, a, b) ==
  LET s == a - b
      alloc == IF SubAllocs /\ ~ImplInRange(s) THEN 1 ELSE 0
  IN IF ImplInRange(s)
     THEN [ok |-> TRUE, value |-> s, reason |-> "None", allocs |-> alloc]
     ELSE [ok |-> FALSE, value |-> 0, reason |-> "Overflow", allocs |-> alloc]

ImplMul(cur, a, qn, qd) ==
  LET num == a * qn
      r == RoundMag(num, qd, MulTieWrong)
      tie == qd > 0 /\ 2 * (AbsI(num) % qd) = qd
      alloc == IF MulAllocs /\ tie THEN 1 ELSE 0
  IN IF ImplInRange(r)
     THEN [ok |-> TRUE, value |-> r, reason |-> "None", allocs |-> alloc]
     ELSE [ok |-> FALSE, value |-> 0, reason |-> "Overflow", allocs |-> alloc]

ImplDiv(cur, a, qn, qd) ==
  LET alloc == IF DivAllocs /\ qn = 0 THEN 1 ELSE 0
  IN IF qn = 0
     THEN IF DivZeroAccepted
          THEN [ok |-> TRUE, value |-> 0, reason |-> "None", allocs |-> alloc]
          ELSE [ok |-> FALSE, value |-> 0, reason |-> "DivByZero", allocs |-> alloc]
     ELSE LET r == RoundMag(a * qd, qn, FALSE)
          IN IF ImplInRange(r)
             THEN [ok |-> TRUE, value |-> r, reason |-> "None", allocs |-> alloc]
             ELSE [ok |-> FALSE, value |-> 0, reason |-> "Overflow", allocs |-> alloc]

ImplCmp(a, b) ==
  LET alloc == IF CmpAllocs /\ a = b THEN 1 ELSE 0
      v == IF a < b THEN -1 ELSE IF a = b THEN 0 ELSE 1
  IN [ok |-> TRUE, value |-> v, reason |-> "None", allocs |-> alloc]

ImplTax(a, bps) ==
  LET den == IF TaxScaleWrong THEN 100 ELSE 10000
      r == RoundMag(a * bps, den, FALSE)
      alloc == IF TaxAllocs /\ bps = 0 THEN 1 ELSE 0
  IN IF ImplInRange(r)
     THEN [ok |-> TRUE, value |-> r, reason |-> "None", allocs |-> alloc]
     ELSE [ok |-> FALSE, value |-> 0, reason |-> "Overflow", allocs |-> alloc]

(* ---------------- independent hot-path oracle ---------------- *)

OraclePow2 == 32768
OracleMin == 0 - OraclePow2
OracleMax == OraclePow2 - 1

OracleInRange(x) == x >= OracleMin /\ x <= OracleMax

OracleAllocs == IF WrongOracle THEN 1 ELSE 0

OracleRound(num, den) ==
  LET neg == num < 0
      M == IF neg THEN -num ELSE num
      q == M \div den
      r == M - q * den
      inc == IF 2 * r > den THEN TRUE
             ELSE IF 2 * r < den THEN FALSE
             ELSE q % 2 = 1
      mag == q + (IF inc THEN 1 ELSE 0)
  IN IF mag = 0 THEN 0 ELSE IF neg THEN -mag ELSE mag

OracleAdd(a, b) ==
  LET s == a + b
  IN IF OracleInRange(s)
     THEN [ok |-> TRUE, value |-> s, reason |-> "None", allocs |-> OracleAllocs]
     ELSE [ok |-> FALSE, value |-> 0, reason |-> "Overflow", allocs |-> OracleAllocs]

OracleSub(a, b) ==
  LET s == a - b
  IN IF OracleInRange(s)
     THEN [ok |-> TRUE, value |-> s, reason |-> "None", allocs |-> OracleAllocs]
     ELSE [ok |-> FALSE, value |-> 0, reason |-> "Overflow", allocs |-> OracleAllocs]

OracleMul(a, qn, qd) ==
  LET r == OracleRound(a * qn, qd)
  IN IF OracleInRange(r)
     THEN [ok |-> TRUE, value |-> r, reason |-> "None", allocs |-> OracleAllocs]
     ELSE [ok |-> FALSE, value |-> 0, reason |-> "Overflow", allocs |-> OracleAllocs]

OracleDiv(a, qn, qd) ==
  IF qn = 0
  THEN [ok |-> FALSE, value |-> 0, reason |-> "DivByZero", allocs |-> OracleAllocs]
  ELSE LET r == OracleRound(a * qd, qn)
       IN IF OracleInRange(r)
          THEN [ok |-> TRUE, value |-> r, reason |-> "None", allocs |-> OracleAllocs]
          ELSE [ok |-> FALSE, value |-> 0, reason |-> "Overflow", allocs |-> OracleAllocs]

OracleCmp(a, b) ==
  LET v == IF a < b THEN -1 ELSE IF a = b THEN 0 ELSE 1
  IN [ok |-> TRUE, value |-> v, reason |-> "None", allocs |-> OracleAllocs]

OracleTax(a, bps) ==
  LET r == OracleRound(a * bps, 10000)
  IN IF OracleInRange(r)
     THEN [ok |-> TRUE, value |-> r, reason |-> "None", allocs |-> OracleAllocs]
     ELSE [ok |-> FALSE, value |-> 0, reason |-> "Overflow", allocs |-> OracleAllocs]

(* ---------------- state ---------------- *)

VARIABLES
  idx,
  cur,
  a,
  b,
  qn,
  qd,
  bps,
  addR,
  subR,
  mulR,
  divR,
  cmpR,
  taxR

vars == <<idx, cur, a, b, qn, qd, bps, addR, subR, mulR, divR, cmpR, taxR>>

Apply(inp) ==
  [add |-> ImplAdd(inp.cur, inp.a, inp.b),
   sub |-> ImplSub(inp.cur, inp.a, inp.b),
   mul |-> ImplMul(inp.cur, inp.a, inp.qn, inp.qd),
   div |-> ImplDiv(inp.cur, inp.a, inp.qn, inp.qd),
   cmp |-> ImplCmp(inp.a, inp.b),
   tax |-> ImplTax(inp.a, inp.bps)]

ResultOk(r) ==
  /\ r.ok \in BOOLEAN
  /\ r.value \in -ValueBound..ValueBound
  /\ r.reason \in {"None", "Overflow", "DivByZero"}
  /\ r.allocs \in 0..1

TypeOk ==
  /\ idx \in 0..(TotalStates - 1)
  /\ cur \in {Currencies[j] : j \in 1..NC}
  /\ a \in {Amounts[j] : j \in 1..NA}
  /\ b \in {Amounts[j] : j \in 1..NA}
  /\ qn \in {-1, 0, 1, 2, 3, 5}
  /\ qd \in {1, 2}
  /\ bps \in {Rates[j] : j \in 1..NR}
  /\ ResultOk(addR)
  /\ ResultOk(subR)
  /\ ResultOk(mulR)
  /\ ResultOk(divR)
  /\ ResultOk(cmpR)
  /\ ResultOk(taxR)

Init ==
  LET inp == InputAt(0)
      s == Apply(inp)
  IN /\ idx = 0
     /\ cur = inp.cur
     /\ a = inp.a
     /\ b = inp.b
     /\ qn = inp.qn
     /\ qd = inp.qd
     /\ bps = inp.bps
     /\ addR = s.add
     /\ subR = s.sub
     /\ mulR = s.mul
     /\ divR = s.div
     /\ cmpR = s.cmp
     /\ taxR = s.tax

Next ==
  LET nxt == (idx + 1) % TotalStates
      inp == InputAt(nxt)
      s == Apply(inp)
  IN /\ idx' = nxt
     /\ cur' = inp.cur
     /\ a' = inp.a
     /\ b' = inp.b
     /\ qn' = inp.qn
     /\ qd' = inp.qd
     /\ bps' = inp.bps
     /\ addR' = s.add
     /\ subR' = s.sub
     /\ mulR' = s.mul
     /\ divR' = s.div
     /\ cmpR' = s.cmp
     /\ taxR' = s.tax

Spec == Init /\ [][Next]_vars

(* ---------------- invariants ---------------- *)

ZeroAllocs ==
  /\ addR.allocs = 0
  /\ subR.allocs = 0
  /\ mulR.allocs = 0
  /\ divR.allocs = 0
  /\ cmpR.allocs = 0
  /\ taxR.allocs = 0

AddExact ==
  /\ addR.ok = OracleAdd(a, b).ok
  /\ addR.value = OracleAdd(a, b).value
  /\ addR.reason = OracleAdd(a, b).reason

SubExact ==
  /\ subR.ok = OracleSub(a, b).ok
  /\ subR.value = OracleSub(a, b).value
  /\ subR.reason = OracleSub(a, b).reason

MulExact ==
  /\ mulR.ok = OracleMul(a, qn, qd).ok
  /\ mulR.value = OracleMul(a, qn, qd).value
  /\ mulR.reason = OracleMul(a, qn, qd).reason

DivExact ==
  /\ divR.ok = OracleDiv(a, qn, qd).ok
  /\ divR.value = OracleDiv(a, qn, qd).value
  /\ divR.reason = OracleDiv(a, qn, qd).reason

CmpExact ==
  /\ cmpR.ok = OracleCmp(a, b).ok
  /\ cmpR.value = OracleCmp(a, b).value
  /\ cmpR.reason = OracleCmp(a, b).reason

TaxExact ==
  /\ taxR.ok = OracleTax(a, bps).ok
  /\ taxR.value = OracleTax(a, bps).value
  /\ taxR.reason = OracleTax(a, bps).reason

DivByZeroRefused ==
  (qn = 0) =>
    (divR.ok = FALSE /\ divR.reason = "DivByZero" /\ divR.value = 0)

TaxZeroRate ==
  (bps = 0) => (taxR.ok = TRUE /\ taxR.value = 0)

OracleAgreement ==
  /\ addR = OracleAdd(a, b)
  /\ subR = OracleSub(a, b)
  /\ mulR = OracleMul(a, qn, qd)
  /\ divR = OracleDiv(a, qn, qd)
  /\ cmpR = OracleCmp(a, b)
  /\ taxR = OracleTax(a, bps)

Inv ==
  /\ TypeOk
  /\ ZeroAllocs
  /\ AddExact
  /\ SubExact
  /\ MulExact
  /\ DivExact
  /\ CmpExact
  /\ TaxExact
  /\ DivByZeroRefused
  /\ TaxZeroRate
  /\ OracleAgreement
=============================================================================
