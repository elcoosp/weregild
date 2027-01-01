----------------------- MODULE weregild_usage_tiers -----------------------
(*
  Protocol-level TLA+ model of weregild usage aggregation and tier rating
  (WER-23).

  Modelled from weregild/usage.blood (UsageLedger.total_between, rate) and
  weregild.model (ref_rate_graduated, ref_rate_volume, ref_window_sum):

    - UsageLedger.total_between sums exact per-event quantities for one
      metric over the half-open window [from, to): an event with at = from
      is counted, an event with at = to is not counted, and adjacent windows
      never count the same event twice;
    - Graduated tier rating slices the aggregated quantity: each tier's
      slice is priced at that tier's own unit price and the per-tier lines
      sum to the charge;
    - Volume tier rating prices the whole quantity at the unit price of the
      tier the quantity reaches (first finite cap at least the quantity, or
      the unbounded tier, or the last tier beyond every finite cap);
    - a non-positive quantity produces no lines and a zero charge.

  Finite abstraction:
    five usage events on metric "m" (one on "n") at timestamps 0..3 with
    quantities 2, 3, 4, 5, 7; window from, to in 0..4; four tier tables
    (caps with -1 as the unbounded sentinel, unit prices in minor units);
    mode graduated or volume; scanned by a deterministic index over
    (from x to x plan x mode) = 200 states.

  Independent oracle (never calls the implementation predicates):
    OracleIndexSum is a set-recursion sum over the selected event indices,
    OracleTierAtUnit scans the tier caps once per unit and OracleUnitSum
    adds the reached unit price for units 1..quantity, OracleVolumeScan
    finds the volume reached tier. The WrongOracle flag perturbs the oracle
    window sum by one so the non-identity mutant proves the oracle is not an
    identity copy of the implementation.

  Main config checks:
    TypeOk                   : finite state domains and bounds
    SumExact                 : aggregated quantity equals the independent
                               exact half-open window oracle
    NoDoubleCount            : [from, s) + [s, to) = [from, to) for every
                               split s
    BoundaryFromIncluded     : an event at = from is counted
    BoundaryIncrement        : [from, t) + quantities at t = [from, t + 1)
    EmptyWindowZero          : to <= from aggregates to zero
    QuantityNonNegative      : aggregated quantity is never negative
    GraduatedSlices          : each slice is in its tier, priced at that
                               tier's unit price, slice-bounded, ordered and
                               sums to the quantity
    GraduatedOracleAgreement : graduated charge equals the per-unit oracle
    VolumePricing            : volume mode has one line at the reached tier
                               price for the whole quantity
    VolumeOracleAgreement    : volume charge equals the reached-tier oracle
    TotalIsLineSum           : total is the sum of the priced lines
    Inv                      : conjunction of the above

  Mutants flip one flag at a time and must fail:
    DoubleCountBoundary    : the window includes events at at = to (counts a
                             boundary twice)
    MissingLastEvent       : the last event in the ledger is skipped
    FlatRate               : graduated mode prices the whole quantity at the
                             first tier's unit price
    GraduatedWrongTier     : graduated slices use the next tier's unit price
    VolumeUsesGraduated    : volume mode prices graduated slices instead of
                             the reached tier
    WrongOracle            : the independent oracle window sum is off by one
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets, TLC

CONSTANTS
  DoubleCountBoundary,
  MissingLastEvent,
  FlatRate,
  GraduatedWrongTier,
  VolumeUsesGraduated,
  WrongOracle

Metric == "m"

Events == <<
  [id |-> "e0", metric |-> "m", qty |-> 2, at |-> 0],
  [id |-> "e1", metric |-> "m", qty |-> 3, at |-> 1],
  [id |-> "e2", metric |-> "n", qty |-> 4, at |-> 1],
  [id |-> "e3", metric |-> "m", qty |-> 5, at |-> 2],
  [id |-> "e4", metric |-> "m", qty |-> 7, at |-> 3]
>>

NE == Len(Events)

(* Tier tables: caps use -1 for the unbounded last tier, prices are minor units. *)
Caps ==
  << <<2, -1>>,
     <<3, 6, -1>>,
     <<-1>>,
     <<1, 4, -1>> >>

Prices ==
  << <<10, 5>>,
     <<10, 8, 4>>,
     <<7>>,
     <<20, 15, 9>> >>

NP == Len(Caps)

TierCount(p) == Len(Caps[p])

(* ---------------- implementation: half-open window aggregation ------------- *)

RECURSIVE ImplFold(_, _, _)
ImplFold(from, to, i) ==
  IF i > NE
  THEN 0
  ELSE LET e == Events[i]
           counted == e.metric = Metric
                      /\ e.at >= from
                      /\ (IF DoubleCountBoundary THEN e.at <= to ELSE e.at < to)
                      /\ ~(MissingLastEvent /\ i = NE)
       IN (IF counted THEN e.qty ELSE 0) + ImplFold(from, to, i + 1)

ImplWindowSum(from, to) == ImplFold(from, to, 1)

(* ---------------- independent exact window oracle ------------------------- *)

OracleSel(from, to) ==
  { i \in 1..NE : Events[i].metric = Metric
                    /\ Events[i].at >= from
                    /\ Events[i].at < to }

RECURSIVE OracleIndexSum(_)
OracleIndexSum(S) ==
  IF S = {}
  THEN 0
  ELSE LET i == CHOOSE j \in S : TRUE
       IN Events[i].qty + OracleIndexSum(S \ {i})

OracleWindowSum(from, to) ==
  OracleIndexSum(OracleSel(from, to)) + (IF WrongOracle THEN 1 ELSE 0)

QtyAt(t) ==
  OracleIndexSum({ i \in 1..NE : Events[i].metric = Metric /\ Events[i].at = t })

(* ---------------- implementation: tier rating ----------------------------- *)

ImplPrice(p, i) ==
  IF GraduatedWrongTier /\ i < TierCount(p)
  THEN Prices[p][i + 1]
  ELSE Prices[p][i]

RECURSIVE GradLinesRec(_, _, _, _)
GradLinesRec(p, i, remaining, floor) ==
  IF i > TierCount(p) \/ remaining <= 0
  THEN <<>>
  ELSE LET cap == Caps[p][i]
           price == ImplPrice(p, i)
           span == IF cap >= 0 THEN cap - floor ELSE remaining
           slice == IF cap >= 0 THEN (IF span < remaining THEN span ELSE remaining) ELSE remaining
           line == IF slice > 0
                   THEN << [tier |-> i, slice |-> slice, price |-> price, amount |-> price * slice] >>
                   ELSE <<>>
           nextFloor == IF cap >= 0 THEN cap ELSE floor
           nextRem == IF cap >= 0 THEN remaining - slice ELSE 0
       IN line \o GradLinesRec(p, i + 1, nextRem, nextFloor)

ImplGraduatedLines(p, q) ==
  IF q <= 0
  THEN <<>>
  ELSE IF FlatRate
       THEN << [tier |-> 1, slice |-> q, price |-> Prices[p][1], amount |-> Prices[p][1] * q] >>
       ELSE GradLinesRec(p, 1, q, 0)

RECURSIVE VolTierImpl(_, _, _)
VolTierImpl(p, i, q) ==
  IF i >= TierCount(p)
  THEN TierCount(p)
  ELSE IF Caps[p][i] < 0 \/ q <= Caps[p][i]
       THEN i
       ELSE VolTierImpl(p, i + 1, q)

ImplVolumeLines(p, q) ==
  IF q <= 0
  THEN <<>>
  ELSE IF VolumeUsesGraduated
       THEN GradLinesRec(p, 1, q, 0)
       ELSE LET r == VolTierImpl(p, 1, q)
            IN << [tier |-> r, slice |-> q, price |-> Prices[p][r], amount |-> Prices[p][r] * q] >>

RECURSIVE LinesSumRec(_, _)
LinesSumRec(ls, i) ==
  IF i > Len(ls) THEN 0 ELSE ls[i].amount + LinesSumRec(ls, i + 1)

LinesSum(ls) == LinesSumRec(ls, 1)

RECURSIVE SliceSumRec(_, _)
SliceSumRec(ls, i) ==
  IF i > Len(ls) THEN 0 ELSE ls[i].slice + SliceSumRec(ls, i + 1)

SliceTotal(ls) == SliceSumRec(ls, 1)

(* ---------------- independent tier rating oracle ------------------------- *)

RECURSIVE OracleTierAtUnit(_, _, _)
OracleTierAtUnit(p, i, u) ==
  IF i >= TierCount(p)
  THEN TierCount(p)
  ELSE IF Caps[p][i] < 0 \/ Caps[p][i] >= u
       THEN i
       ELSE OracleTierAtUnit(p, i + 1, u)

RECURSIVE OracleUnitSum(_, _, _)
OracleUnitSum(p, u, q) ==
  IF u > q
  THEN 0
  ELSE Prices[p][OracleTierAtUnit(p, 1, u)] + OracleUnitSum(p, u + 1, q)

OracleGraduatedTotal(p, q) ==
  IF q <= 0 THEN 0 ELSE OracleUnitSum(p, 1, q)

RECURSIVE OracleVolumeScan(_, _, _)
OracleVolumeScan(p, i, q) ==
  IF i >= TierCount(p)
  THEN TierCount(p)
  ELSE IF Caps[p][i] < 0 \/ q <= Caps[p][i]
       THEN i
       ELSE OracleVolumeScan(p, i + 1, q)

OracleVolumeTier(p, q) == OracleVolumeScan(p, 1, q)

OracleVolumeTotal(p, q) ==
  IF q <= 0 THEN 0 ELSE Prices[p][OracleVolumeTier(p, q)] * q

(* ---------------- finite input scan --------------------------------------- *)

NW == 5

TotalStates == NW * NW * NP * 2

InputAt(i) ==
  LET wf == i % NW
      wt == (i \div NW) % NW
      ip == (i \div (NW * NW)) % NP
      md == (i \div (NW * NW * NP)) % 2
  IN [ from |-> wf,
       to |-> wt,
       plan |-> ip + 1,
       mode |-> (IF md = 0 THEN "Graduated" ELSE "Volume") ]

Eval(inp) ==
  LET q == ImplWindowSum(inp.from, inp.to)
      ls == IF inp.mode = "Graduated"
            THEN ImplGraduatedLines(inp.plan, q)
            ELSE ImplVolumeLines(inp.plan, q)
  IN [qty |-> q, lines |-> ls, total |-> LinesSum(ls)]

(* ---------------- state ---------------------------------------------------- *)

VARIABLES
  idx,
  wFrom,
  wTo,
  plan,
  mode,
  aggQty,
  lines,
  total

vars == <<idx, wFrom, wTo, plan, mode, aggQty, lines, total>>

Init ==
  LET inp == InputAt(0)
      r == Eval(inp)
  IN /\ idx = 0
     /\ wFrom = inp.from
     /\ wTo = inp.to
     /\ plan = inp.plan
     /\ mode = inp.mode
     /\ aggQty = r.qty
     /\ lines = r.lines
     /\ total = r.total

Next ==
  LET nxt == (idx + 1) % TotalStates
      inp == InputAt(nxt)
      r == Eval(inp)
  IN /\ idx' = nxt
     /\ wFrom' = inp.from
     /\ wTo' = inp.to
     /\ plan' = inp.plan
     /\ mode' = inp.mode
     /\ aggQty' = r.qty
     /\ lines' = r.lines
     /\ total' = r.total

Spec == Init /\ [][Next]_vars

(* ---------------- invariants ----------------------------------------------- *)

TypeOk ==
  /\ idx \in 0..(TotalStates - 1)
  /\ wFrom \in 0..4
  /\ wTo \in 0..4
  /\ plan \in 1..NP
  /\ mode \in {"Graduated", "Volume"}
  /\ aggQty \in -1000..1000
  /\ (\A j \in 1..Len(lines) :
        /\ lines[j].tier \in 1..NP
        /\ lines[j].slice \in -1000..1000
        /\ lines[j].price \in 0..100000
        /\ lines[j].amount \in -1000000..1000000)
  /\ total \in -1000000..1000000

SumExact ==
  aggQty = OracleWindowSum(wFrom, wTo)

NoDoubleCount ==
  \A s \in 0..4 :
    (wFrom <= s /\ s <= wTo) =>
      ImplWindowSum(wFrom, s) + ImplWindowSum(s, wTo) = ImplWindowSum(wFrom, wTo)

BoundaryFromIncluded ==
  ImplWindowSum(wFrom, wFrom + 1) = QtyAt(wFrom)

BoundaryIncrement ==
  \A t \in wFrom..4 :
    ImplWindowSum(wFrom, t) + QtyAt(t) = ImplWindowSum(wFrom, t + 1)

EmptyWindowZero ==
  (wTo <= wFrom) => aggQty = 0

QuantityNonNegative ==
  aggQty >= 0

GraduatedSlices ==
  mode = "Graduated" =>
    LET n == TierCount(plan)
    IN /\ (aggQty > 0 => Len(lines) > 0)
       /\ (aggQty <= 0 => Len(lines) = 0)
       /\ (\A j \in 1..Len(lines) :
             /\ lines[j].tier \in 1..n
             /\ lines[j].slice > 0
             /\ lines[j].price = Prices[plan][lines[j].tier]
             /\ lines[j].amount = Prices[plan][lines[j].tier] * lines[j].slice
             /\ (Caps[plan][lines[j].tier] < 0
                  \/ lines[j].slice <= Caps[plan][lines[j].tier]
                       - (IF lines[j].tier = 1 THEN 0 ELSE Caps[plan][lines[j].tier - 1])))
       /\ (\A j \in 2..Len(lines) : lines[j].tier > lines[j - 1].tier)
       /\ SliceTotal(lines) = aggQty

GraduatedOracleAgreement ==
  mode = "Graduated" => total = OracleGraduatedTotal(plan, aggQty)

VolumePricing ==
  mode = "Volume" =>
    /\ (aggQty > 0 => Len(lines) = 1)
    /\ (aggQty <= 0 => Len(lines) = 0)
    /\ (aggQty > 0 =>
          LET r == OracleVolumeTier(plan, aggQty)
          IN /\ lines[1].tier = r
             /\ lines[1].slice = aggQty
             /\ lines[1].price = Prices[plan][r]
             /\ lines[1].amount = Prices[plan][r] * aggQty)

VolumeOracleAgreement ==
  mode = "Volume" => total = OracleVolumeTotal(plan, aggQty)

TotalIsLineSum ==
  total = LinesSum(lines)

Inv ==
  /\ TypeOk
  /\ SumExact
  /\ NoDoubleCount
  /\ BoundaryFromIncluded
  /\ BoundaryIncrement
  /\ EmptyWindowZero
  /\ QuantityNonNegative
  /\ GraduatedSlices
  /\ GraduatedOracleAgreement
  /\ VolumePricing
  /\ VolumeOracleAgreement
  /\ TotalIsLineSum
=============================================================================
