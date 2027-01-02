----------------------- MODULE weregild_allocation -----------------------
(*
  Protocol-level TLA+ model of weregild's largest-remainder allocation (WER-07).

  Modelled from weregild/model.blood ref_allocate (and decimal allocation):
    exact share   = budget * weight[i] / total_weight
    floor[i]      = exact share rounded down
    remainder[i]  = budget * weight[i] mod total_weight
    leftover      = budget - sum floor[i]
  The leftover minor units go one each to the indices with the largest
  remainders, ties to the earlier index.

  Finite abstraction:
    three weights in 0..4 (at least one positive), budgets 0..6, and the
    resulting allocation vector. State is (budget, weights, alloc); Next picks
    a new finite input pair and recomputes the deterministic allocation.
    The weight range reaches 4 so a weight-clamping defect is observable.

  Independent oracle (never calls the implementation predicates, and owned by
  its marked oracle block):
    OSumUpTo / OTotalW / OFloorVec / ORemVec / OLeftOver / ORanks /
    OracleAlloc re-derive the largest-remainder allocation from (b, w) with
    their own recursive sum, own floor/remainder/leftover arithmetic and own
    ranking predicate; OracleOk compares the state allocation with it. The
    oracle shares no implementation helper (SumRange, EffWeight/EffVec,
    TotalWeight, FloorOf, RemainderOf, SumFloor, Leftover, Outranks,
    SelectSet, SelectedCount, LargestRemainderAlloc). WrongOracle adds one
    unit to index 1 of the oracle's allocation, proving OracleAgreement is not
    an identity copy. WeightCap clamps every implementation weight above 3 to
    3: it is invisible on the previous 0..3 weight domain, satisfies
    conservation, floor/ceil bounds and non-negativity, and is caught only by
    OracleAgreement.

  Main config checks:
    TypeOk              : budget, weights and allocation stay in their domains
    Conservation        : sum(alloc) = budget
    FloorOrCeil         : every alloc[i] is floor[i] or ceil[i]
    NoNegative          : every alloc[i] >= 0
    OracleAgreement     : alloc equals the independent oracle allocation

  Mutants flip one flag at a time and must fail:
    RoundDownAll        : allocate every floor and drop the leftover
    CeilAll             : allocate ceil instead of floor for every share
    LostRemainder       : distribute leftover-1 units instead of leftover
    ReverseTieBreak     : break remainder ties toward the later index
    ExtraFirst          : give the whole leftover to index 1
    NegativeAlloc       : subtract one unit from index 1 (move it to index 2)
    ComplementRemainder : rank shares by the complement of their remainder
    WeightCap           : clamp every weight above 3 to 3 (only the oracle
                          catches it, and the previous model passed it)
    WrongOracle         : the independent oracle adds one unit to index 1
*)
EXTENDS Naturals, Integers, FiniteSets, TLC

CONSTANTS
  N,
  RoundDownAll,
  CeilAll,
  LostRemainder,
  ReverseTieBreak,
  ExtraFirst,
  NegativeAlloc,
  ComplementRemainder,
  WeightCap,
  WrongOracle

Budgets == 0..6
WeightVecs == { w \in [1..N -> 0..4] : \E i \in 1..N : w[i] > 0 }

RECURSIVE SumRange(_, _)
SumRange(f, n) ==
  IF n = 0 THEN 0 ELSE f[n] + SumRange(f, n - 1)

EffWeight(w, i) == IF WeightCap /\ w[i] > 3 THEN 3 ELSE w[i]
EffVec(w) == [i \in 1..N |-> EffWeight(w, i)]

TotalWeight(w) == SumRange(EffVec(w), N)

FloorOf(b, w) ==
  [i \in 1..N |-> (b * EffVec(w)[i]) \div TotalWeight(w)]

RemainderOf(b, w) ==
  [i \in 1..N |->
    LET r == (b * EffVec(w)[i]) % TotalWeight(w)
    IN IF ComplementRemainder
       THEN (TotalWeight(w) - r) % TotalWeight(w)
       ELSE r]

SumFloor(b, w) == SumRange(FloorOf(b, w), N)

Leftover(b, w) == b - SumFloor(b, w)

Outranks(b, w, i, j) ==
  \/ RemainderOf(b, w)[i] > RemainderOf(b, w)[j]
  \/ /\ RemainderOf(b, w)[i] = RemainderOf(b, w)[j]
     /\ IF ReverseTieBreak THEN i > j ELSE i < j

SelectSet(b, w, k) ==
  CHOOSE S \in SUBSET (1..N) :
    /\ Cardinality(S) = k
    /\ \A i \in S : \A j \in (1..N) \ S : Outranks(b, w, i, j)

SelectedCount(b, w) ==
  IF RoundDownAll THEN 0
  ELSE IF LostRemainder THEN
    IF Leftover(b, w) > 0 THEN Leftover(b, w) - 1 ELSE 0
  ELSE Leftover(b, w)

LargestRemainderAlloc(b, w) ==
  LET f == FloorOf(b, w)
      S == SelectSet(b, w, SelectedCount(b, w))
  IN [i \in 1..N |-> f[i] + (IF i \in S THEN 1 ELSE 0)]

CeilAlloc(b, w) ==
  LET f == FloorOf(b, w)
      r == RemainderOf(b, w)
  IN [i \in 1..N |-> f[i] + (IF r[i] > 0 THEN 1 ELSE 0)]

ExtraFirstAlloc(b, w) ==
  LET f == FloorOf(b, w)
  IN [i \in 1..N |-> f[i] + (IF i = 1 THEN Leftover(b, w) ELSE 0)]

NegativeAllocVec(b, w) ==
  LET base == LargestRemainderAlloc(b, w)
  IN [i \in 1..N |-> base[i] + (IF i = 1 THEN -1 ELSE IF i = 2 THEN 1 ELSE 0)]

ComputeAlloc(b, w) ==
  IF CeilAll THEN CeilAlloc(b, w)
  ELSE IF ExtraFirst THEN ExtraFirstAlloc(b, w)
  ELSE IF NegativeAlloc THEN NegativeAllocVec(b, w)
  ELSE LargestRemainderAlloc(b, w)

(* ORACLE-BEGIN *)
(* Independent largest-remainder oracle: own recursive sum, own floor,
   remainder and leftover arithmetic, own ranking predicate and own
   allocation, with no implementation helper or mutant flag. *)

RECURSIVE OSumUpTo(_, _)
OSumUpTo(f, i) ==
  IF i = 0 THEN 0 ELSE f[i] + OSumUpTo(f, i - 1)

OTotalW(w) == OSumUpTo(w, N)

OFloorVec(b, w) ==
  [i \in 1..N |-> (b * w[i]) \div OTotalW(w)]

ORemVec(b, w) ==
  [i \in 1..N |-> (b * w[i]) % OTotalW(w)]

OLeftOver(b, w) == b - OSumUpTo(OFloorVec(b, w), N)

ORanks(b, w, i, j) ==
  IF ORemVec(b, w)[i] > ORemVec(b, w)[j] THEN TRUE
  ELSE IF ORemVec(b, w)[i] < ORemVec(b, w)[j] THEN FALSE
  ELSE i < j

OracleAlloc(b, w) ==
  LET f == OFloorVec(b, w)
      S == CHOOSE S \in SUBSET (1..N) :
             /\ Cardinality(S) = OLeftOver(b, w)
             /\ \A i \in S : \A j \in (1..N) \ S : ORanks(b, w, i, j)
      base == [i \in 1..N |-> f[i] + (IF i \in S THEN 1 ELSE 0)]
  IN IF WrongOracle
     THEN [i \in 1..N |-> base[i] + (IF i = 1 THEN 1 ELSE 0)]
     ELSE base

OracleOk(b, w, a) == a = OracleAlloc(b, w)
(* ORACLE-END *)

VARIABLES
  budget,
  weights,
  alloc

vars == <<budget, weights, alloc>>

TypeOk ==
  /\ budget \in Budgets
  /\ weights \in WeightVecs
  /\ alloc \in [1..N -> -3..10]

Init ==
  /\ budget = 0
  /\ weights = [i \in 1..N |-> 1]
  /\ alloc = ComputeAlloc(0, [i \in 1..N |-> 1])

Next ==
  \E b \in Budgets, w \in WeightVecs:
    /\ budget' = b
    /\ weights' = w
    /\ alloc' = ComputeAlloc(b, w)

Spec ==
  Init /\ [][Next]_vars

SumAlloc == SumRange(alloc, N)

Conservation ==
  SumAlloc = budget

FloorOrCeil ==
  \A i \in 1..N:
    LET f == FloorOf(budget, weights)[i]
        c == IF RemainderOf(budget, weights)[i] = 0 THEN f ELSE f + 1
    IN alloc[i] = f \/ alloc[i] = c

NoNegative ==
  \A i \in 1..N: alloc[i] >= 0

OracleAgreement ==
  OracleOk(budget, weights, alloc)

Inv ==
  /\ TypeOk
  /\ Conservation
  /\ FloorOrCeil
  /\ NoNegative
  (* oracle-load-bearing-clause *)
  /\ OracleAgreement
=============================================================================
