----------------------- MODULE weregild_totality -----------------------
(*
  Protocol-level TLA+ model of weregild's totality contract (WER-17):
  no public API traps on bad input, every failure is a declared error, and
  no unchecked indexing or division by zero sits on a reachable path.

  Modelled from the real decision logic of the public API:

    money_div       weregild/money.blood Money.div: a zero divisor fails
                    std.DivByZero (declared) rather than trapping;
    money_minor     Money.minor: hi != 0, lo > 2^63 and lo == 2^63 with a
                    positive sign all fail std.Overflow (declared), and
                    lo == 2^63 with a negative sign maps to i64.MIN;
    prorate         weregild/proration.blood prorate: negative kept/total
                    days fail std.Malformed, total == 0 fails std.DivByZero;
    cycle_new       weregild/subscription.blood Cycle.new: end < start and
                    a length overflowing i64 fail std.Malformed;
    cycle_days      Cycle.days: saturating_sub clamps to the i64 range,
                    so a direct-literal extreme cycle never traps;
    cycle_overlap   Cycle.overlap: disjoint cycles return 0, otherwise
                    saturating_sub clamps to the i64 range;
    usage_validate  weregild/usage.blood UsageEvent.validate: empty id,
                    empty metric and non-positive quantity fail the
                    declared UsageError values;
    usage_rate      usage.rate: empty tier table fails std.Malformed
                    before any tier index;
    usage_charge_total
                    usage.sum_lines: empty tier table fails std.Malformed
                    before plan.tiers[0] is read;
    fx_custom       weregild/fx.blood FxTable.custom: empty or oversized
                    table, bad code, non-positive rate and duplicate code
                    fail std.Malformed;
    fx_to_target    fx.FxTable.lookup + to_target: a missing currency
                    fails std.Malformed and a zero rate fails
                    std.DivByZero;
    einvoice_date   weregild/einvoice.blood valid_issue_date: length 10,
                    separators, digits, year 1..9999, month 1..12 and the
                    calendar day limit including leap years.

  Finite domain:
    Calls is a deterministic sequence built from small boundary grids
    (extremes of i64, zero divisors, negative day counts, empty tier
    tables, timezone-free calendar boundary dates, flag combinations).
    Every reachable call is scanned once by a deterministic index.

  Independent oracle:
    OracleCall never reads the implementation flags and re-derives the
    expected outcome from a separate decision function; einvoice_date
    uses an independent month-length sequence and leap-year arrangement.
    The WrongOracle mutant perturbs the oracle so agreement cannot be an
    identity copy.

  Main config checks Inv =
      TypeOk            state domains are finite/bounded
      NoTrap            no modelled public call ever traps
      ErrorsDeclared    every failure is in that operation's fails set
      NoUncheckedIndex  empty tier tables fail std.Malformed, never index
      NoDivByZero       every zero divisor fails std.DivByZero
      OracleAgreement   implementation verdict equals the oracle verdict

  Mutants flip one flag at a time and must fail:
    DivZeroGuardMissing    remove the zero-divisor guard (trap)
    MinorCastUnchecked     remove Money.minor range guards (trap)
    CycleInvertedAccepted  accept end < start (oracle disagreement)
    CycleOverflowAccepted  accept an overflowing cycle length
    SaturateWrap           non-saturating subtraction (i64 trap)
    TiersIndexUnchecked    index tiers[0] on an empty tier table (trap)
    UsageValidateWeak      accept an empty usage event id
    FxCustomDuplicate      accept duplicate custom rate codes
    FxUnwrapNone           unwrap a missing currency lookup (trap)
    EinvoiceWrongLeap      wrong century leap rule
    WrongOracle            perturb the independent oracle
*)
EXTENDS Naturals, Integers, Sequences

CONSTANTS
  DivZeroGuardMissing,
  MinorCastUnchecked,
  CycleInvertedAccepted,
  CycleOverflowAccepted,
  SaturateWrap,
  TiersIndexUnchecked,
  UsageValidateWeak,
  FxCustomDuplicate,
  FxUnwrapNone,
  EinvoiceWrongLeap,
  WrongOracle

(* Finite abstraction of the i64 range: the boundary behaviour of the
   guards, casts and saturating arithmetic is preserved at these scaled
   bounds (TLC works in machine-sized integers). *)
MinI == -8
MaxI == 7
CastBound == 8

(* ---------------- outcomes ---------------- *)

Ok(v) == [kind |-> "ok", err |-> "", val |-> v]
Err(e) == [kind |-> "err", err |-> e, val |-> 0]
TrapRes == [kind |-> "trap", err |-> "", val |-> 0]

DeclaredErrors(op) ==
  IF op = "money_div" THEN {"InvalidScale", "DivByZero", "Overflow"}
  ELSE IF op = "money_minor" THEN {"Overflow"}
  ELSE IF op = "prorate" THEN {"Malformed", "DivByZero", "InvalidScale", "Overflow"}
  ELSE IF op = "cycle_new" THEN {"Malformed"}
  ELSE IF op = "cycle_days" THEN {}
  ELSE IF op = "cycle_overlap" THEN {}
  ELSE IF op = "usage_validate" THEN {"EmptyId", "EmptyMetric", "NonPositiveQuantity"}
  ELSE IF op = "usage_rate" THEN {"Malformed", "InvalidScale", "Overflow"}
  ELSE IF op = "usage_charge_total" THEN {"Malformed", "InvalidScale", "Overflow"}
  ELSE IF op = "fx_custom" THEN {"Malformed"}
  ELSE IF op = "fx_to_target" THEN {"InvalidScale", "DivByZero", "Overflow", "Malformed"}
  ELSE IF op = "einvoice_date" THEN {}
  ELSE {}

(* ---------------- finite call domain ---------------- *)

Endpoints == <<MinI, -1, 0, 1, MaxI>>
NEnd == 5
Endpoints4 == <<MinI, -1, 0, MaxI>>
NEnd4 == 4

DivCalls == [i \in 1..9 |->
  [op |-> "money_div",
   d |-> <<-1, 0, 1>>[((i - 1) % 3) + 1],
   a |-> (((i - 1) \div 3) - 1)]]

MinorLos == <<0, 1, MaxI, CastBound, 9>>
MinorCalls == [i \in 1..20 |->
  [op |-> "money_minor",
   lo |-> MinorLos[((i - 1) % 5) + 1],
   hi |-> ((i - 1) \div 5) % 2,
   neg |-> (((i - 1) \div 10) % 2) = 1]]

ProrateVals == <<-1, 0, 1, 2>>
ProrateCalls == [i \in 1..16 |->
  [op |-> "prorate",
   kept |-> ProrateVals[((i - 1) % 4) + 1],
   total |-> ProrateVals[((i - 1) \div 4) + 1]]]

CycleNewCalls == [i \in 1..(NEnd * NEnd) |->
  [op |-> "cycle_new",
   s |-> Endpoints[((i - 1) \div NEnd) + 1],
   e |-> Endpoints[((i - 1) % NEnd) + 1]]]

CycleDaysCalls == [i \in 1..(NEnd * NEnd) |->
  [op |-> "cycle_days",
   s |-> Endpoints[((i - 1) \div NEnd) + 1],
   e |-> Endpoints[((i - 1) % NEnd) + 1]]]

CyclePairs == [i \in 1..(NEnd4 * NEnd4) |->
  [s |-> Endpoints4[((i - 1) \div NEnd4) + 1],
   e |-> Endpoints4[((i - 1) % NEnd4) + 1]]]

CycleOverlapCalls == [i \in 1..((NEnd4 * NEnd4) * (NEnd4 * NEnd4)) |->
  LET a == CyclePairs[((i - 1) \div 16) + 1]
      b == CyclePairs[((i - 1) % 16) + 1]
  IN [op |-> "cycle_overlap",
      s1 |-> a.s, e1 |-> a.e, s2 |-> b.s, e2 |-> b.e]]

UsageValidateCalls == [i \in 1..8 |->
  [op |-> "usage_validate",
   idEmpty |-> ((i - 1) % 2) = 1,
   metricEmpty |-> (((i - 1) \div 2) % 2) = 1,
   qtyPos |-> (((i - 1) \div 4) % 2) = 1]]

UsageRateCalls == [i \in 1..12 |->
  [op |-> "usage_rate",
   n |-> (i - 1) \div 4,
   mode |-> IF (((i - 1) \div 2) % 2) = 1 THEN "Volume" ELSE "Graduated",
   qtyPos |-> ((i - 1) % 2) = 1]]

UsageChargeCalls == [i \in 1..9 |->
  [op |-> "usage_charge_total",
   ntiers |-> (i - 1) \div 3,
   nlines |-> (i - 1) % 3]]

FxNs == <<0, 1, 2, 65>>
FxCustomCalls == [i \in 1..32 |->
  [op |-> "fx_custom",
   n |-> FxNs[((i - 1) % 4) + 1],
   codeOk |-> (((i - 1) \div 4) % 2) = 1,
   ratePos |-> (((i - 1) \div 8) % 2) = 1,
   duplicate |-> (((i - 1) \div 16) % 2) = 1]]

FxToTargetCalls == [i \in 1..4 |->
  [op |-> "fx_to_target",
   srcPresent |-> ((i - 1) % 2) = 1,
   srcPositive |-> (((i - 1) \div 2) % 2) = 1]]

DateSpecs == <<
  [len |-> 10, sep |-> TRUE,  dig |-> TRUE,  y |-> 2024, m |-> 2,  d |-> 29],
  [len |-> 10, sep |-> TRUE,  dig |-> TRUE,  y |-> 2023, m |-> 2,  d |-> 29],
  [len |-> 10, sep |-> TRUE,  dig |-> TRUE,  y |-> 1900, m |-> 2,  d |-> 29],
  [len |-> 10, sep |-> TRUE,  dig |-> TRUE,  y |-> 2000, m |-> 2,  d |-> 29],
  [len |-> 10, sep |-> TRUE,  dig |-> TRUE,  y |-> 2024, m |-> 2,  d |-> 28],
  [len |-> 10, sep |-> TRUE,  dig |-> TRUE,  y |-> 2024, m |-> 4,  d |-> 30],
  [len |-> 10, sep |-> TRUE,  dig |-> TRUE,  y |-> 2024, m |-> 4,  d |-> 31],
  [len |-> 10, sep |-> TRUE,  dig |-> TRUE,  y |-> 0,    m |-> 1,  d |-> 1],
  [len |-> 10, sep |-> TRUE,  dig |-> TRUE,  y |-> 1,    m |-> 1,  d |-> 1],
  [len |-> 10, sep |-> TRUE,  dig |-> TRUE,  y |-> 9999, m |-> 12, d |-> 31],
  [len |-> 10, sep |-> TRUE,  dig |-> TRUE,  y |-> 2024, m |-> 13, d |-> 1],
  [len |-> 10, sep |-> TRUE,  dig |-> TRUE,  y |-> 2024, m |-> 0,  d |-> 1],
  [len |-> 10, sep |-> TRUE,  dig |-> TRUE,  y |-> 2024, m |-> 1,  d |-> 0],
  [len |-> 10, sep |-> FALSE, dig |-> TRUE,  y |-> 2024, m |-> 1,  d |-> 1],
  [len |-> 10, sep |-> TRUE,  dig |-> FALSE, y |-> 2024, m |-> 1,  d |-> 1],
  [len |-> 9,  sep |-> TRUE,  dig |-> TRUE,  y |-> 2024, m |-> 1,  d |-> 1],
  [len |-> 0,  sep |-> TRUE,  dig |-> TRUE,  y |-> 0,    m |-> 0,  d |-> 0],
  [len |-> 11, sep |-> TRUE,  dig |-> TRUE,  y |-> 2024, m |-> 1,  d |-> 1]
>>

DateCalls == [i \in 1..Len(DateSpecs) |->
  [op |-> "einvoice_date",
   len |-> DateSpecs[i].len,
   sep |-> DateSpecs[i].sep,
   dig |-> DateSpecs[i].dig,
   y |-> DateSpecs[i].y,
   m |-> DateSpecs[i].m,
   d |-> DateSpecs[i].d]]

Calls ==
  DivCalls \o MinorCalls \o ProrateCalls \o CycleNewCalls \o CycleDaysCalls
  \o CycleOverlapCalls \o UsageValidateCalls \o UsageRateCalls
  \o UsageChargeCalls \o FxCustomCalls \o FxToTargetCalls \o DateCalls

NC == Len(Calls)

(* ---------------- implementation decision logic ---------------- *)

LimitImpl(y, m) ==
  IF m = 2
  THEN IF (y % 4 = 0 /\ y % 100 # 0) \/ y % 400 = 0 THEN 29 ELSE 28
  ELSE IF m = 4 \/ m = 6 \/ m = 9 \/ m = 11 THEN 30 ELSE 31

LimitWrongLeap(y, m) ==
  IF m = 2
  THEN IF y % 4 = 0 THEN 29 ELSE 28
  ELSE IF m = 4 \/ m = 6 \/ m = 9 \/ m = 11 THEN 30 ELSE 31

ImplCall(c) ==
  IF c.op = "money_div" THEN
    IF c.d = 0
    THEN (IF DivZeroGuardMissing THEN TrapRes ELSE Err("DivByZero"))
    ELSE Ok(0)
  ELSE IF c.op = "money_minor" THEN
    LET v == IF c.neg THEN -c.lo ELSE c.lo
    IN IF MinorCastUnchecked
       THEN IF c.hi # 0 THEN TrapRes
            ELSE IF c.lo > CastBound THEN TrapRes
            ELSE IF c.lo = CastBound /\ ~c.neg THEN TrapRes
            ELSE Ok(v)
       ELSE IF c.hi # 0 THEN Err("Overflow")
            ELSE IF c.lo > CastBound THEN Err("Overflow")
            ELSE IF c.lo = CastBound
                 THEN IF c.neg THEN Ok(MinI) ELSE Err("Overflow")
                 ELSE Ok(v)
  ELSE IF c.op = "prorate" THEN
    IF c.kept < 0 \/ c.total < 0 THEN Err("Malformed")
    ELSE IF c.total = 0
         THEN (IF DivZeroGuardMissing THEN TrapRes ELSE Err("DivByZero"))
         ELSE Ok(0)
  ELSE IF c.op = "cycle_new" THEN
    IF ~CycleInvertedAccepted /\ c.e < c.s THEN Err("Malformed")
    ELSE IF ~CycleOverflowAccepted /\ c.s < 0 /\ c.e > c.s + MaxI
         THEN Err("Malformed")
         ELSE Ok(0)
  ELSE IF c.op = "cycle_days" THEN
    LET d == c.e - c.s
    IN IF SaturateWrap
       THEN IF d > MaxI \/ d < MinI THEN TrapRes ELSE Ok(d)
       ELSE IF d > MaxI THEN Ok(MaxI)
            ELSE IF d < MinI THEN Ok(MinI)
            ELSE Ok(d)
  ELSE IF c.op = "cycle_overlap" THEN
    LET st == IF c.s1 > c.s2 THEN c.s1 ELSE c.s2
        en == IF c.e1 < c.e2 THEN c.e1 ELSE c.e2
        d == en - st
    IN IF en <= st THEN Ok(0)
       ELSE IF SaturateWrap
            THEN IF d > MaxI THEN TrapRes ELSE Ok(d)
            ELSE IF d > MaxI THEN Ok(MaxI) ELSE Ok(d)
  ELSE IF c.op = "usage_validate" THEN
    IF ~UsageValidateWeak /\ c.idEmpty THEN Err("EmptyId")
    ELSE IF c.metricEmpty THEN Err("EmptyMetric")
    ELSE IF ~c.qtyPos THEN Err("NonPositiveQuantity")
    ELSE Ok(0)
  ELSE IF c.op = "usage_rate" THEN
    IF c.n = 0
    THEN (IF TiersIndexUnchecked THEN TrapRes ELSE Err("Malformed"))
    ELSE Ok(0)
  ELSE IF c.op = "usage_charge_total" THEN
    IF c.ntiers = 0
    THEN (IF TiersIndexUnchecked THEN TrapRes ELSE Err("Malformed"))
    ELSE Ok(0)
  ELSE IF c.op = "fx_custom" THEN
    LET dup == c.duplicate /\ c.n >= 2
    IN IF c.n = 0 \/ c.n > 64 THEN Err("Malformed")
       ELSE IF ~c.codeOk \/ ~c.ratePos THEN Err("Malformed")
       ELSE IF dup
            THEN (IF FxCustomDuplicate THEN Ok(0) ELSE Err("Malformed"))
            ELSE Ok(0)
  ELSE IF c.op = "fx_to_target" THEN
    IF ~c.srcPresent
    THEN (IF FxUnwrapNone THEN TrapRes ELSE Err("Malformed"))
    ELSE IF ~c.srcPositive
         THEN (IF DivZeroGuardMissing THEN TrapRes ELSE Err("DivByZero"))
         ELSE Ok(0)
  ELSE IF c.op = "einvoice_date" THEN
    IF c.len # 10 THEN Ok(0)
    ELSE IF ~c.sep THEN Ok(0)
    ELSE IF ~c.dig THEN Ok(0)
    ELSE IF c.y = 0 THEN Ok(0)
    ELSE IF c.m < 1 \/ c.m > 12 THEN Ok(0)
    ELSE IF EinvoiceWrongLeap
         THEN Ok(IF c.d >= 1 /\ c.d <= LimitWrongLeap(c.y, c.m) THEN 1 ELSE 0)
         ELSE Ok(IF c.d >= 1 /\ c.d <= LimitImpl(c.y, c.m) THEN 1 ELSE 0)
  ELSE Ok(0)

(* ---------------- independent oracle ---------------- *)

OracleDays == <<31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31>>

OracleLeap(y) == y % 4 = 0 /\ (y % 100 # 0 \/ y % 400 = 0)

OracleValidDate(y, m, d) ==
  /\ y >= 1 /\ y <= 9999
  /\ m >= 1 /\ m <= 12
  /\ d >= 1
  /\ d <= (OracleDays[m] + (IF m = 2 /\ OracleLeap(y) THEN 1 ELSE 0))

OracleDecision(c) ==
  IF c.op = "money_div" THEN
    IF c.d = 0 THEN Err("DivByZero") ELSE Ok(0)
  ELSE IF c.op = "money_minor" THEN
    IF c.hi # 0 THEN Err("Overflow")
    ELSE IF c.lo > CastBound THEN Err("Overflow")
    ELSE IF c.lo = CastBound
         THEN IF c.neg THEN Ok(MinI) ELSE Err("Overflow")
         ELSE Ok(IF c.neg THEN -c.lo ELSE c.lo)
  ELSE IF c.op = "prorate" THEN
    IF c.kept < 0 \/ c.total < 0 THEN Err("Malformed")
    ELSE IF c.total = 0 THEN Err("DivByZero")
    ELSE Ok(0)
  ELSE IF c.op = "cycle_new" THEN
    IF c.e < c.s THEN Err("Malformed")
    ELSE IF c.s < 0 /\ c.e > c.s + MaxI THEN Err("Malformed")
    ELSE Ok(0)
  ELSE IF c.op = "cycle_days" THEN
    LET d == c.e - c.s
    IN IF d > MaxI THEN Ok(MaxI)
       ELSE IF d < MinI THEN Ok(MinI)
       ELSE Ok(d)
  ELSE IF c.op = "cycle_overlap" THEN
    LET st == IF c.s1 > c.s2 THEN c.s1 ELSE c.s2
        en == IF c.e1 < c.e2 THEN c.e1 ELSE c.e2
    IN IF en <= st THEN Ok(0)
       ELSE IF en - st > MaxI THEN Ok(MaxI)
       ELSE Ok(en - st)
  ELSE IF c.op = "usage_validate" THEN
    IF c.idEmpty THEN Err("EmptyId")
    ELSE IF c.metricEmpty THEN Err("EmptyMetric")
    ELSE IF ~c.qtyPos THEN Err("NonPositiveQuantity")
    ELSE Ok(0)
  ELSE IF c.op = "usage_rate" THEN
    IF c.n = 0 THEN Err("Malformed") ELSE Ok(0)
  ELSE IF c.op = "usage_charge_total" THEN
    IF c.ntiers = 0 THEN Err("Malformed") ELSE Ok(0)
  ELSE IF c.op = "fx_custom" THEN
    IF c.n = 0 \/ c.n > 64 THEN Err("Malformed")
    ELSE IF ~c.codeOk \/ ~c.ratePos THEN Err("Malformed")
    ELSE IF c.duplicate /\ c.n >= 2 THEN Err("Malformed")
    ELSE Ok(0)
  ELSE IF c.op = "fx_to_target" THEN
    IF ~c.srcPresent THEN Err("Malformed")
    ELSE IF ~c.srcPositive THEN Err("DivByZero")
    ELSE Ok(0)
  ELSE IF c.op = "einvoice_date" THEN
    IF c.len # 10 \/ ~c.sep \/ ~c.dig THEN Ok(0)
    ELSE Ok(IF OracleValidDate(c.y, c.m, c.d) THEN 1 ELSE 0)
  ELSE Ok(0)

Perturb(v) ==
  IF v.kind = "ok"
  THEN [kind |-> "err", err |-> "Malformed", val |-> 0]
  ELSE [kind |-> "ok", err |-> "", val |-> 0]

OracleCall(c) ==
  LET v == OracleDecision(c)
  IN IF WrongOracle THEN Perturb(v) ELSE v

(* ---------------- state ---------------- *)

VARIABLES idx, call, impl, oracle
vars == <<idx, call, impl, oracle>>

Init ==
  LET c == Calls[1]
  IN /\ idx = 0
     /\ call = c
     /\ impl = ImplCall(c)
     /\ oracle = OracleCall(c)

Next ==
  LET nxt == (idx + 1) % NC
      c == Calls[nxt + 1]
  IN /\ idx' = nxt
     /\ call' = c
     /\ impl' = ImplCall(c)
     /\ oracle' = OracleCall(c)

Spec == Init /\ [][Next]_vars

(* ---------------- invariants ---------------- *)

TypeOk ==
  /\ idx \in 0..(NC - 1)
  /\ call \in {Calls[j] : j \in 1..NC}
  /\ impl.kind \in {"ok", "err", "trap"}
  /\ oracle.kind \in {"ok", "err"}
  /\ impl.val \in Int
  /\ oracle.val \in Int

NoTrap == impl.kind # "trap"

ErrorsDeclared == impl.kind = "err" => impl.err \in DeclaredErrors(call.op)

ZeroDivisorScenario ==
  \/ (call.op = "money_div" /\ call.d = 0)
  \/ (call.op = "prorate" /\ call.kept >= 0 /\ call.total = 0)
  \/ (call.op = "fx_to_target" /\ call.srcPresent /\ ~call.srcPositive)

NoDivByZero ==
  ZeroDivisorScenario =>
    /\ impl.kind = "err"
    /\ impl.err = "DivByZero"

NoUncheckedIndex ==
  /\ (call.op = "usage_rate" /\ call.n = 0) =>
       /\ impl.kind = "err"
       /\ impl.err = "Malformed"
  /\ (call.op = "usage_charge_total" /\ call.ntiers = 0) =>
       /\ impl.kind = "err"
       /\ impl.err = "Malformed"

OracleAgreement ==
  /\ (impl.kind = "ok" => oracle.kind = "ok" /\ impl.val = oracle.val)
  /\ (impl.kind = "err" => oracle.kind = "err" /\ impl.err = oracle.err)

Inv ==
  /\ TypeOk
  /\ NoTrap
  /\ ErrorsDeclared
  /\ NoDivByZero
  /\ NoUncheckedIndex
  /\ OracleAgreement

=======================================================================
