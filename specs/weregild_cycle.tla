----------------------- MODULE weregild_cycle -----------------------
(*
  Protocol-level TLA+ model of weregild's billing-cycle geometry and
  subscription status machine (WER-24).

  Modelled from weregild/subscription.blood:
    Cycle.new rejects end_day < start_day and an overflowing span;
    Cycle.days is saturating_sub(end_day, start_day);
    Cycle.overlap is max(start) to min(end), zero when disjoint, with
    saturating subtraction;
    Cycle.contains is the half-open membership start_day <= day < end_day;
    SubscriptionStatus is Trialing | Active | Canceled with the total
    functions trial, activate and cancel; each command sets its status
    unconditionally from any prior status (trial -> Trialing,
    activate -> Active, cancel -> Canceled), matching
    weregild.model.ref_status_transition.

  Finite abstraction:
    DAYS = -C..C with saturation bound C (mirrors the i64 range: a span
    beyond C clamps to +C, a reversed extreme clamps to -C);
    CYCLES = every [start_day, end_day] pair over DAYS, including direct
    struct literals that bypass Cycle.new (overflowing and reversed);
    NewValid(c) is the Cycle.new acceptance relation (end >= start and
    span <= C), so valid cycles get exact geometry and extreme literals
    get saturation with no wrap.

  Independent oracle (ORACLE-BEGIN/ORACLE-END block):
    the block owns its own day-set walk (ODayWalk steps from start_day by
    +1 using equality and cardinality caps only, never subtraction or an
    ordering comparison), its own length (ODaySet cardinality), its own
    containment (set membership), its own overlap (set-intersection
    cardinality), its own acceptance relation (reachability in 0..C
    successor steps via OValid) and its own status table (OStatuses,
    OracleTransitions, OracleNext). It calls no implementation helper and
    reads no implementation flag except OracleNonIdentity, which shifts
    the oracle length by one so the agreement invariants are not identity
    copies.

  Main config checks:
    TypeOk                    : all domains stay finite
    DaysInclusiveExclusive    : start in the cycle, end out of it, and the
                                contained-day count equals the cycle length
    DaysBounds                : days stay inside -C..C
    OverlapRange              : overlap is non-negative and at most C
    OverlapSymmetry           : overlap(a, b) = overlap(b, a)
    OverlapDisjointZero       : end <= start on either side gives zero
    SaturationBound           : saturating subtraction never leaves -C..C
    SaturationExact           : saturating subtraction equals the clamp
                                of end_day - start_day (no wrap)
    ExtremesSaturate          : (-C, C) saturates to C, (C, -C) to -C and
                                (C, C) is zero
    AllowedTransitionsOnly    : every (status, command) transition equals
                                the oracle table
    CommandTargets            : trial -> Trialing, activate -> Active and
                                cancel -> Canceled from every status
    StatusProgression         : every step is a member of the oracle table
    OracleAgreement           : ValidOracleAgreement (NewValid equals the
                                oracle acceptance relation), plus
                                DaysOracleAgreement, ContainsOracleAgreement
                                and OverlapOracleAgreement on oracle-valid
                                cycles (oracle-load-bearing-clause)

  Mutants flip one flag at a time and must fail:
    DaysOffByOne              : days adds one day
    OverlapInverted           : disjoint cycles report a value, overlapping
                                cycles report zero
    ContainsWrong             : contains includes end_day and excludes
                                start_day
    SaturateWrap              : saturation wraps around instead of clamping
    WrongTarget               : activate and cancel swap their target status
    NoOpCancel                : cancel leaves the prior status unchanged
    NewValidTooStrict         : Cycle.new rejects zero-length and full-span
                                cycles (every remaining invariant holds
                                vacuously or unchanged, so only oracle
                                agreement catches it; the previous model
                                missed it)
    OracleNonIdentity         : the day oracle is off by one
*)
EXTENDS Naturals, Integers, FiniteSets

CONSTANTS
  DaysOffByOne,
  OverlapInverted,
  ContainsWrong,
  SaturateWrap,
  WrongTarget,
  NoOpCancel,
  NewValidTooStrict,
  OracleNonIdentity

C == 3

D == -C..C

Cycles == { [start_day |-> s, end_day |-> e] : s \in D, e \in D }

CycleCases ==
  { [kind |-> "cycle", c |-> [start_day |-> s, end_day |-> e], day |-> d]
    : s \in D, e \in D, d \in D }

OverlapCases ==
  { [kind |-> "overlap",
     ca |-> [start_day |-> s1, end_day |-> e1],
     cb |-> [start_day |-> s2, end_day |-> e2]]
    : s1 \in D, e1 \in D, s2 \in D, e2 \in D }

Commands == {"trial", "activate", "cancel"}

Statuses == {"Trialing", "Active", "Canceled"}

StatusCases ==
  { [kind |-> "status", status |-> s, cmd |-> cmd] : s \in Statuses, cmd \in Commands }

Cases == CycleCases \union OverlapCases \union StatusCases

(* Implementation geometry (weregild.subscription.Cycle). *)

Clamp(x) == IF x > C THEN C ELSE IF x < -C THEN -C ELSE x

Wrap(x) == IF x > C THEN x - (2 * C + 1) ELSE IF x < -C THEN x + (2 * C + 1) ELSE x

ImplSatSub(x, y) == IF SaturateWrap THEN Wrap(x - y) ELSE Clamp(x - y)

ImplDays(c) ==
  ImplSatSub(c.end_day, c.start_day) + (IF DaysOffByOne THEN 1 ELSE 0)

NewValid(c) ==
  IF NewValidTooStrict
  THEN c.end_day > c.start_day /\ c.end_day - c.start_day < C
  ELSE c.end_day >= c.start_day /\ c.end_day - c.start_day <= C

ImplOverlap(a, b) ==
  LET start == IF a.start_day > b.start_day THEN a.start_day ELSE b.start_day
      end == IF a.end_day < b.end_day THEN a.end_day ELSE b.end_day
  IN IF OverlapInverted
     THEN IF end <= start THEN ImplSatSub(end, start) ELSE 0
     ELSE IF end <= start THEN 0 ELSE ImplSatSub(end, start)

ImplContains(c, d) ==
  IF ContainsWrong
  THEN d > c.start_day /\ d <= c.end_day
  ELSE d >= c.start_day /\ d < c.end_day

(* Implementation status transition ladder. *)

ImplNext(s, cmd) ==
  IF cmd = "cancel"
  THEN IF NoOpCancel THEN s ELSE IF WrongTarget THEN "Active" ELSE "Canceled"
  ELSE IF cmd = "activate"
  THEN IF WrongTarget THEN "Canceled" ELSE "Active"
  ELSE "Trialing"

(* ORACLE-BEGIN *)
(* Structurally independent cycle and status oracle: day sets are built by
   successor stepping from start_day to end_day (equality only, capped by
   cardinality), length is the set cardinality, containment is set membership,
   overlap is set-intersection cardinality, Cycle.new acceptance is
   reachability in 0..C successor steps and the status machine is an explicit
   transition table over its own status set. This block uses no subtraction,
   no quotient or remainder, and calls no implementation helper or domain. *)

RECURSIVE ODayWalk(_, _, _)
ODayWalk(cur, end, acc) ==
  IF cur = end THEN acc
  ELSE IF cur \in acc THEN acc
  ELSE IF Cardinality(acc) = C THEN acc
  ELSE ODayWalk(cur + 1, end, acc \union {cur})

ODaySet(c) == ODayWalk(c.start_day, c.end_day, {})

OValid(c) == \E k \in 0..C : c.start_day + k = c.end_day

ODaysVal(c) == Cardinality(ODaySet(c)) + (IF OracleNonIdentity THEN 1 ELSE 0)

OContainsVal(c, d) == d \in ODaySet(c)

OOverlapVal(a, b) == Cardinality(ODaySet(a) \cap ODaySet(b))

OStatuses == {"Trialing", "Active", "Canceled"}

OracleTransitions ==
  { <<"Trialing", "trial", "Trialing">>,
    <<"Trialing", "activate", "Active">>,
    <<"Trialing", "cancel", "Canceled">>,
    <<"Active", "trial", "Trialing">>,
    <<"Active", "activate", "Active">>,
    <<"Active", "cancel", "Canceled">>,
    <<"Canceled", "trial", "Trialing">>,
    <<"Canceled", "activate", "Active">>,
    <<"Canceled", "cancel", "Canceled">> }

OracleNext(s, cmd) == CHOOSE r \in OStatuses : <<s, cmd, r>> \in OracleTransitions
(* ORACLE-END *)

VARIABLES
  probe

vars == <<probe>>

Init == probe \in Cases

Next == probe' \in Cases

Spec == Init /\ [][Next]_probe

TypeOk ==
  /\ probe \in Cases
  /\ \A c \in Cycles:
       /\ ImplDays(c) \in -(C + 1)..(C + 1)
       /\ -C <= ImplSatSub(c.end_day, c.start_day)
       /\ ImplSatSub(c.end_day, c.start_day) <= C
  /\ \A s \in Statuses, cmd \in Commands: ImplNext(s, cmd) \in Statuses

ValidOracleAgreement ==
  \A c \in Cycles: NewValid(c) = OValid(c)

DaysOracleAgreement ==
  \A c \in Cycles: OValid(c) => ImplDays(c) = ODaysVal(c)

ContainsOracleAgreement ==
  \A c \in Cycles, d \in D:
    OValid(c) => ImplContains(c, d) = OContainsVal(c, d)

OverlapOracleAgreement ==
  \A a, b \in Cycles:
    OValid(a) /\ OValid(b) => ImplOverlap(a, b) = OOverlapVal(a, b)

OracleAgreement ==
  /\ ValidOracleAgreement
  /\ DaysOracleAgreement
  /\ ContainsOracleAgreement
  /\ OverlapOracleAgreement

DaysInclusiveExclusive ==
  \A c \in Cycles:
    NewValid(c) =>
      /\ (c.end_day > c.start_day => ImplContains(c, c.start_day))
      /\ ~ImplContains(c, c.end_day)
      /\ Cardinality({ d \in D : ImplContains(c, d) }) = ImplDays(c)

DaysBounds ==
  \A c \in Cycles: -C <= ImplDays(c) /\ ImplDays(c) <= C

OverlapRange ==
  \A a, b \in Cycles: 0 <= ImplOverlap(a, b) /\ ImplOverlap(a, b) <= C

OverlapSymmetry ==
  \A a, b \in Cycles: ImplOverlap(a, b) = ImplOverlap(b, a)

OverlapDisjointZero ==
  \A a, b \in Cycles:
    (a.end_day <= b.start_day \/ b.end_day <= a.start_day)
      => ImplOverlap(a, b) = 0

SaturationBound ==
  \A c \in Cycles:
    -C <= ImplSatSub(c.end_day, c.start_day)
    /\ ImplSatSub(c.end_day, c.start_day) <= C

SaturationExact ==
  \A c \in Cycles:
    ImplSatSub(c.end_day, c.start_day) = Clamp(c.end_day - c.start_day)

ExtremesSaturate ==
  /\ ImplSatSub(C, -C) = C
  /\ ImplSatSub(-C, C) = -C
  /\ ImplSatSub(C, C) = 0

AllowedTransitionsOnly ==
  \A s \in Statuses, cmd \in Commands: ImplNext(s, cmd) = OracleNext(s, cmd)

CommandTargets ==
  \A s \in Statuses:
    /\ ImplNext(s, "trial") = "Trialing"
    /\ ImplNext(s, "activate") = "Active"
    /\ ImplNext(s, "cancel") = "Canceled"

StatusProgression ==
  \A s \in Statuses, cmd \in Commands:
    <<s, cmd, ImplNext(s, cmd)>> \in OracleTransitions

Inv ==
  /\ TypeOk
  /\ DaysInclusiveExclusive
  /\ DaysBounds
  /\ OverlapRange
  /\ OverlapSymmetry
  /\ OverlapDisjointZero
  /\ SaturationBound
  /\ SaturationExact
  /\ ExtremesSaturate
  /\ AllowedTransitionsOnly
  /\ CommandTargets
  /\ StatusProgression
  (* oracle-load-bearing-clause *)
  /\ OracleAgreement
=============================================================================
