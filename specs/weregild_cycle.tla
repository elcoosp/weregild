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

  Independent geometry oracle:
    OracleDays counts days one step at a time from start_day until
    end_day (recursion, never subtraction) and OracleContains searches an
    explicit offset range 0..C-1, so neither copies the implementation's
    inequality predicate; OracleOverlap is the cardinality of the
    intersection of those oracle day sets, never the min/max formula.
    OracleNonIdentity shifts OracleDays by one, proving the agreement
    invariants are not identity copies.

  Independent status oracle:
    OracleTransitions is an explicit table of every (status, command,
    next) triple; implementation ImplNext is an if-else ladder compared
    against the table, and OracleNext selects from the table.

  Main config checks:
    TypeOk                    : all domains stay finite
    DaysOracleAgreement       : valid cycle days equal the oracle count
    DaysInclusiveExclusive    : start in the cycle, end out of it, and the
                                contained-day count equals the cycle length
    DaysBounds                : days stay inside -C..C
    ContainsOracleAgreement   : valid contains equals the oracle membership
    OverlapOracleAgreement    : valid overlap equals the oracle overlap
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

  Mutants flip one flag at a time and must fail:
    DaysOffByOne              : days adds one day
    OverlapInverted           : disjoint cycles report a value, overlapping
                                cycles report zero
    ContainsWrong             : contains includes end_day and excludes
                                start_day
    SaturateWrap              : saturation wraps around instead of clamping
    WrongTarget               : activate and cancel swap their target status
    NoOpCancel                : cancel leaves the prior status unchanged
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

NewValid(c) == c.end_day >= c.start_day /\ c.end_day - c.start_day <= C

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

(* Independent geometry oracle: step counting and offset search, never
   the implementation's subtraction or inequality predicate. *)

RECURSIVE OracleCount(_, _)
OracleCount(c, k) ==
  IF k >= C \/ c.start_day + k >= c.end_day
  THEN k
  ELSE OracleCount(c, k + 1)

OracleDays(c) == OracleCount(c, 0) + (IF OracleNonIdentity THEN 1 ELSE 0)

OracleContains(c, d) ==
  \E k \in 0..(C - 1) : c.start_day + k = d /\ c.start_day + k < c.end_day

OracleDaySet(c) == { d \in D : OracleContains(c, d) }

OracleOverlap(a, b) == Cardinality(OracleDaySet(a) \cap OracleDaySet(b))

(* Implementation status transition ladder. *)

ImplNext(s, cmd) ==
  IF cmd = "cancel"
  THEN IF NoOpCancel THEN s ELSE IF WrongTarget THEN "Active" ELSE "Canceled"
  ELSE IF cmd = "activate"
  THEN IF WrongTarget THEN "Canceled" ELSE "Active"
  ELSE "Trialing"

(* Independent status oracle: explicit transition table. *)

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

OracleNext(s, cmd) == CHOOSE r \in Statuses : <<s, cmd, r>> \in OracleTransitions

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

DaysOracleAgreement ==
  \A c \in Cycles: NewValid(c) => ImplDays(c) = OracleDays(c)

DaysInclusiveExclusive ==
  \A c \in Cycles:
    NewValid(c) =>
      /\ (c.end_day > c.start_day => ImplContains(c, c.start_day))
      /\ ~ImplContains(c, c.end_day)
      /\ Cardinality({ d \in D : ImplContains(c, d) }) = ImplDays(c)

DaysBounds ==
  \A c \in Cycles: -C <= ImplDays(c) /\ ImplDays(c) <= C

ContainsOracleAgreement ==
  \A c \in Cycles, d \in D:
    NewValid(c) => ImplContains(c, d) = OracleContains(c, d)

OverlapOracleAgreement ==
  \A a, b \in Cycles:
    NewValid(a) /\ NewValid(b) => ImplOverlap(a, b) = OracleOverlap(a, b)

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
  /\ DaysOracleAgreement
  /\ DaysInclusiveExclusive
  /\ DaysBounds
  /\ ContainsOracleAgreement
  /\ OverlapOracleAgreement
  /\ OverlapRange
  /\ OverlapSymmetry
  /\ OverlapDisjointZero
  /\ SaturationBound
  /\ SaturationExact
  /\ ExtremesSaturate
  /\ AllowedTransitionsOnly
  /\ CommandTargets
  /\ StatusProgression
=============================================================================
