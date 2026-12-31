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
    three weights in 0..3 (at least one positive), budgets 0..6, and the
    resulting allocation vector. State is (budget, weights, alloc); Next picks
    a new finite input pair and recomputes the deterministic allocation.

  Main config checks:
    Conservation        : sum(alloc) = budget
    FloorOrCeil         : every alloc[i] is floor[i] or ceil[i]
    NoNegative          : every alloc[i] >= 0
    TieBreakDeterministic: alloc equals the canonical largest-remainder result
                           with ties broken to the earlier index
  Mutants remove one rule at a time and must fail:
    RoundDownAll        : allocate every floor and drop the leftover
    CeilAll             : allocate ceil instead of floor for every share
    LostRemainder       : distribute leftover-1 units instead of leftover
    ReverseTieBreak     : break remainder ties toward the later index
    ExtraFirst          : give the whole leftover to index 1
    NegativeAlloc       : subtract one unit from index 1 (move it to index 2)
    ComplementRemainder : rank shares by the complement of their remainder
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
  ComplementRemainder

Budgets == 0..6
WeightVecs == { w \in [1..N -> 0..3] : \E i \in 1..N : w[i] > 0 }

RECURSIVE SumRange(_, _)
SumRange(f, n) ==
  IF n = 0 THEN 0 ELSE f[n] + SumRange(f, n - 1)

TotalWeight(w) == SumRange(w, N)

FloorOf(b, w) ==
  [i \in 1..N |-> (b * w[i]) \div TotalWeight(w)]

RemainderOf(b, w) ==
  [i \in 1..N |->
    LET r == (b * w[i]) % TotalWeight(w)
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

CanonicalAlloc(b, w) ==
  LET tw == SumRange(w, N)
      f == [i \in 1..N |-> (b * w[i]) \div tw]
      r == [i \in 1..N |-> (b * w[i]) % tw]
      lft == b - SumRange(f, N)
      S == CHOOSE S \in SUBSET (1..N) :
             /\ Cardinality(S) = lft
             /\ \A i \in S : \A j \in (1..N) \ S :
                  r[i] > r[j] \/ (r[i] = r[j] /\ i < j)
  IN [i \in 1..N |-> f[i] + (IF i \in S THEN 1 ELSE 0)]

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

TieBreakDeterministic ==
  alloc = CanonicalAlloc(budget, weights)

Inv ==
  /\ TypeOk
  /\ Conservation
  /\ FloorOrCeil
  /\ NoNegative
  /\ TieBreakDeterministic
=============================================================================
