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
    - two events on the same metric and timestamp are both counted (the
      ledger never deduplicates by timestamp);
    - Graduated tier rating slices the aggregated quantity: each tier's
      slice is priced at that tier's own unit price and the per-tier lines
      sum to the charge;
    - Volume tier rating prices the whole quantity at the unit price of the
      tier the quantity reaches (first finite cap at least the quantity, or
      the unbounded tier, or the last tier beyond every finite cap);
    - a non-positive quantity produces no lines and a zero charge.

  Finite abstraction:
    six usage events (five on metric "m", one on "n") at timestamps 0..3
    with quantities 2, 3, 1, 5, 7 on "m" (3 and 1 both at timestamp 1) and
    4 on "n"; window from, to in 0..4; four tier tables (caps with -1 as the
    unbounded sentinel, unit prices in minor units); mode graduated or
    volume; scanned by a deterministic index over (from x to x plan x mode)
    = 200 states. The duplicate timestamp on "m" makes q = 4 and q = 6
    reachable, hitting the plan 4 cap 4 and the plan 2 cap 6 exactly.

  Independent oracle (never calls the implementation predicates, and owned
  by the marked oracle block):
    OracleSel/OracleIndexSum is a set-recursion sum over the selected event
    indices, OReachedTier picks the reached tier as the minimum of a
    candidate set rather than a cap scan, OracleUnitSum/OracleGraduatedTotal
    price each unit through OReachedTier, OracleVolumeTotal prices the whole
    quantity through OReachedTier and OracleOk is the agreement predicate.
    The WrongOracle flag perturbs the oracle window sum by one so the
    non-identity mutant proves the oracle is not an identity copy of the
    implementation. The gate checks the oracle block calls no implementation
    symbol and self-tests that check against a leaking oracle.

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
    VolumePricing            : volume mode has one line for the whole
                               quantity, priced at its line's tier
    TotalIsLineSum           : total is the sum of the priced lines
    OracleAgreement          : total equals the independent tier oracle
                               (the load-bearing clause)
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
    GraduatedGap           : the first finite tier slices one unit short and
                             pushes it into the next tier; structurally valid
                             and caught only by OracleAgreement
    DropDuplicateTimestamp : drops an event whose timestamp matches the
                             previous event; invisible on the previous ledger,
                             which had no same-timestamp event on metric "m"
    WrongOracle            : the independent oracle window sum is off by one
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets, TLC

CONSTANTS
  DoubleCountBoundary,
  MissingLastEvent,
  FlatRate,
  GraduatedWrongTier,
  VolumeUsesGraduated,
  GraduatedGap,
  DropDuplicateTimestamp,
  WrongOracle

Metric == "m"

Events == <<
  [id |-> "e0", metric |-> "m", qty |-> 2, at |-> 0],
  [id |-> "e1", metric |-> "m", qty |-> 3, at |-> 1],
  [id |-> "e5", metric |-> "m", qty |-> 1, at |-> 1],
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
           duplicate == DropDuplicateTimestamp /\ i > 1 /\ e.at = Events[i - 1].at
           counted == e.metric = Metric
                      /\ e.at >= from
                      /\ (IF DoubleCountBoundary THEN e.at <= to ELSE e.at < to)
                      /\ ~(MissingLastEvent /\ i = NE)
                      /\ ~duplicate
       IN (IF counted THEN e.qty ELSE 0) + ImplFold(from, to, i + 1)

ImplWindowSum(from, to) == ImplFold(from, to, 1)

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
           rawSlice == IF cap >= 0 THEN (IF span < remaining THEN span ELSE remaining) ELSE remaining
           slice == IF GraduatedGap /\ i = 1 /\ cap >= 2 /\ rawSlice >= 2
                   THEN rawSlice - 1
                   ELSE rawSlice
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

(* ---------------- ORACLE-BEGIN ------------------------------------------- *)
(* Independent window and tier oracle. It owns its selection predicate, its
   set-recursion sum, its reached-tier set-minimum choice, its per-unit
   pricing and its agreement predicate; it calls no implementation predicate
   or mutant flag other than WrongOracle. *)

OSelected(e, from, to) ==
  e.metric = Metric /\ e.at >= from /\ e.at < to

OracleSel(from, to) ==
  { i \in 1..NE : OSelected(Events[i], from, to) }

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

OReachedTier(p, limit) ==
  LET cand == { i \in 1..TierCount(p) : Caps[p][i] < 0 \/ limit <= Caps[p][i] }
  IN IF cand = {} THEN TierCount(p)
     ELSE CHOOSE i \in cand : \A j \in cand : i <= j

OracleTierAtUnit(p, u) == OReachedTier(p, u)

OracleVolumeTier(p, q) == OReachedTier(p, q)

RECURSIVE OracleUnitSum(_, _, _)
OracleUnitSum(p, u, q) ==
  IF u > q
  THEN 0
  ELSE Prices[p][OracleTierAtUnit(p, u)] + OracleUnitSum(p, u + 1, q)

OracleGraduatedTotal(p, q) ==
  IF q <= 0 THEN 0 ELSE OracleUnitSum(p, 1, q)

OracleVolumeTotal(p, q) ==
  IF q <= 0 THEN 0 ELSE Prices[p][OracleVolumeTier(p, q)] * q

OracleOk(md, p, q, t) ==
  IF md = "Graduated"
  THEN t = OracleGraduatedTotal(p, q)
  ELSE t = OracleVolumeTotal(p, q)
(* ---------------- ORACLE-END --------------------------------------------- *)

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

VolumePricing ==
  mode = "Volume" =>
    /\ (aggQty > 0 => Len(lines) = 1)
    /\ (aggQty <= 0 => Len(lines) = 0)
    /\ (aggQty > 0 =>
          /\ lines[1].tier \in 1..TierCount(plan)
             /\ lines[1].slice = aggQty
             /\ lines[1].price = Prices[plan][lines[1].tier]
             /\ lines[1].amount = Prices[plan][lines[1].tier] * lines[1].slice)

TotalIsLineSum ==
  total = LinesSum(lines)

OracleAgreement ==
  OracleOk(mode, plan, aggQty, total)

Inv ==
  /\ TypeOk
  /\ SumExact
  /\ NoDoubleCount
  /\ BoundaryFromIncluded
  /\ BoundaryIncrement
  /\ EmptyWindowZero
  /\ QuantityNonNegative
  /\ GraduatedSlices
  /\ VolumePricing
  /\ TotalIsLineSum
  (* oracle-load-bearing-clause *)
  /\ OracleAgreement
=============================================================================
