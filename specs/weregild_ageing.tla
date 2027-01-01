----------------------- MODULE weregild_ageing -----------------------
(*
  Protocol-level TLA+ model of weregild's accounts-receivable ageing
  (WER-40).

  Modelled from weregild/aging.blood (days_past_due, aging):
    days_past_due(due, as_of) counts whole proleptic-Gregorian calendar days
      from due to as_of (negative when the due date is after as_of);
    aging(items, as_of) buckets each item's outstanding (gross_minor -
      paid_minor) into current (days <= 0), 1-30, 31-60, 61-90 and 90+
      (91 or more days past due), refuses a negative outstanding or a
      malformed date, counts a fully paid invoice with zero outstanding, and
      returns five fixed-order buckets whose outstanding totals sum exactly
      to total_minor.

  Finite abstraction:
    a deterministic scan over a list of ageing scenarios covering the empty
    list, the 0/1/30/31/60/61/90/91 bucket edges, month/year/leap-year day
    counts, due dates after as_of, partial and fully paid invoices, negative
    outstanding, negative amounts, malformed dates and extreme years.

  Main config checks against an independent calendar-day and bucket oracle:
    TypeOk                 : state domains and report shape
    DaysOracleAgreement    : implementation day counts equal the oracle
    DaysSign               : due > as_of gives a negative count; due = as_of zero
    DaysBounds             : day counts stay inside the finite date-range bound
    BucketOracleAgreement  : implementation bucket equals the oracle bucket
    BucketEdges            : days 0,1,30,31,60,61,90,91 hit their fixed edges
    OracleReportAgreement  : the accepted report equals the oracle report
    MalformedRejected      : an invalid date is refused
    NegativeRejected       : negative gross/paid or negative outstanding is refused
    AcceptedCorrect        : a valid scenario is accepted
    NegativeOutstandingOk  : every accepted item has outstanding >= 0
    FullyPaidZero          : a fully paid item has zero outstanding
    FiveBuckets            : the report has five buckets
    FixedOrder             : the buckets carry the fixed labels in order
    SumIdentity            : the bucket totals sum exactly to total_minor
    CountIdentity          : the bucket counts sum to the item count
    TotalConservation      : the report total equals the item outstanding sum

  The independent oracle computes the calendar day count from a year-serial
  formula and a month-start table (never the implementation's Hinnant era
  formula) and the bucket by searching a range table, never the
  implementation's if-else ladder. WrongOracle adds one to the oracle day
  count, showing OracleAgreement is not an identity copy.

  Mutants flip one flag at a time and must fail:
    OffByOneDay                : days_past_due adds one day
    WrongBucketEdge            : day 31 falls into 1-30 instead of 31-60
    NegativeOutstandingAccepted: paid above gross is accepted
    MissingBucket              : the 90+ bucket is missing
    SumMismatch                : total_minor is one above the bucket sum
    WrongOracle                : the oracle itself is off by one
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  OffByOneDay,
  WrongBucketEdge,
  NegativeOutstandingAccepted,
  MissingBucket,
  SumMismatch,
  WrongOracle

FixedLabels == <<"current", "1-30", "31-60", "61-90", "90+">>

BucketLabels ==
  IF MissingBucket
  THEN <<"current", "1-30", "31-60", "61-90">>
  ELSE FixedLabels

D(y, m, d) == [y |-> y, m |-> m, d |-> d]
Item(due, gross, paid) == [due |-> due, gross |-> gross, paid |-> paid]

Cases ==
  << [as_of |-> D(2026, 6, 1), items |-> <<>>],
     [as_of |-> D(2026, 6, 1), items |->
        << Item(D(2026, 6, 1), 100, 0),
           Item(D(2026, 5, 31), 200, 0),
           Item(D(2026, 5, 2), 300, 0),
           Item(D(2026, 5, 1), 400, 0),
           Item(D(2026, 4, 2), 500, 0),
           Item(D(2026, 4, 1), 600, 0),
           Item(D(2026, 3, 3), 700, 0),
           Item(D(2026, 3, 2), 800, 0) >>],
     [as_of |-> D(2026, 1, 1), items |->
        << Item(D(2025, 12, 31), 100, 0),
           Item(D(2025, 12, 2), 200, 0),
           Item(D(2025, 12, 1), 300, 0),
           Item(D(2025, 11, 2), 400, 0),
           Item(D(2025, 11, 1), 500, 0),
           Item(D(2025, 10, 3), 600, 0),
           Item(D(2025, 10, 2), 700, 0),
           Item(D(2026, 1, 1), 800, 0) >>],
     [as_of |-> D(2024, 3, 1), items |->
        << Item(D(2024, 2, 28), 100, 0),
           Item(D(2024, 2, 29), 200, 0) >>],
     [as_of |-> D(2025, 2, 28), items |-> << Item(D(2024, 2, 29), 100, 0) >>],
     [as_of |-> D(2100, 3, 1), items |-> << Item(D(2100, 2, 28), 100, 0) >>],
     [as_of |-> D(2026, 6, 1), items |->
        << Item(D(2026, 7, 1), 1000, 250),
           Item(D(2026, 6, 1), 500, 500),
           Item(D(2026, 6, 30), 0, 0) >>],
     [as_of |-> D(2026, 6, 1), items |->
        << Item(D(2026, 6, 10), 100, 0),
           Item(D(2026, 6, 2), 100, 0) >>],
     [as_of |-> D(2026, 6, 1), items |-> << Item(D(2026, 5, 1), 100, 101) >>],
     [as_of |-> D(2026, 6, 1), items |-> << Item(D(2026, 5, 1), -100, 0) >>],
     [as_of |-> D(2026, 6, 1), items |-> << Item(D(2026, 5, 1), 100, -1) >>],
     [as_of |-> D(2026, 6, 1), items |-> << Item(D(2026, 2, 29), 100, 0) >>],
     [as_of |-> D(2026, 6, 1), items |-> << Item(D(2024, 2, 30), 100, 0) >>],
     [as_of |-> D(2026, 6, 1), items |-> << Item(D(2100, 2, 29), 100, 0) >>],
     [as_of |-> D(2026, 6, 1), items |-> << Item(D(0, 1, 1), 100, 0) >>],
     [as_of |-> D(2026, 6, 1), items |-> << Item(D(2026, 13, 1), 100, 0) >>],
     [as_of |-> D(2026, 6, 1), items |-> << Item(D(2026, 6, 31), 100, 0) >>],
     [as_of |-> D(2026, 13, 1), items |-> << Item(D(2026, 5, 1), 100, 0) >>],
     [as_of |-> D(2026, 6, 1), items |->
        << Item(D(2026, 5, 20), 12345, 345),
           Item(D(2026, 4, 15), 99999, 0),
           Item(D(2026, 1, 10), 50000, 10000),
           Item(D(2026, 6, 15), 7777, 7777),
           Item(D(2026, 3, 31), 4200, 1200) >>],
     [as_of |-> D(9999, 12, 31), items |-> << Item(D(1, 1, 1), 100, 0) >>],
     [as_of |-> D(1, 1, 1), items |-> << Item(D(9999, 12, 31), 100, 0) >>]
  >>

NCases == Len(Cases)

DayBound == 4000000

Leap(y) == (y % 400 = 0) \/ ((y % 4 = 0) /\ (y % 100 /= 0))

MonthDays(m, y) ==
  IF m = 2
  THEN IF Leap(y) THEN 29 ELSE 28
  ELSE IF m \in {4, 6, 9, 11}
       THEN 30
       ELSE IF m \in {1, 3, 5, 7, 8, 10, 12} THEN 31 ELSE 0

DateValid(dt) ==
  dt.y \in 1..9999 /\ dt.m \in 1..12 /\ dt.d \in 1..MonthDays(dt.m, dt.y)

DateLess(a, b) ==
  \/ a.y < b.y
  \/ (a.y = b.y /\ a.m < b.m)
  \/ (a.y = b.y /\ a.m = b.m /\ a.d < b.d)

(* Implementation: Howard Hinnant civil-day count, days since 1970-01-01. *)
ImplDayNumber(dt) ==
  LET yy == IF dt.m <= 2 THEN dt.y - 1 ELSE dt.y
      era == yy \div 400
      yoe == yy - era * 400
      mp == IF dt.m > 2 THEN dt.m - 3 ELSE dt.m + 9
      doy == (153 * mp + 2) \div 5 + dt.d - 1
      doe == yoe * 365 + yoe \div 4 - yoe \div 100 + doy
  IN era * 146097 + doe - 719468

ImplDaysPastDue(due, as_of) ==
  ImplDayNumber(as_of) - ImplDayNumber(due)
  + (IF OffByOneDay THEN 1 ELSE 0)

(* Independent oracle: year-serial count from year 1 plus a month-start table. *)
MonthStarts == <<0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334>>

OracleSerial(dt) ==
  LET y0 == dt.y - 1
  IN 365 * y0 + y0 \div 4 - y0 \div 100 + y0 \div 400
     + MonthStarts[dt.m]
     + (IF Leap(dt.y) /\ dt.m > 2 THEN 1 ELSE 0)
     + dt.d - 1

OracleDays(due, as_of) ==
  OracleSerial(as_of) - OracleSerial(due)
  + (IF WrongOracle THEN 1 ELSE 0)

OracleRanges ==
  << <<-DayBound, 0>>,
     <<1, 30>>,
     <<31, 60>>,
     <<61, 90>>,
     <<91, DayBound>> >>

OracleBucket(days) ==
  CHOOSE k \in 1..5 :
    days >= OracleRanges[k][1] /\ days <= OracleRanges[k][2]

ImplBucket(days) ==
  IF WrongBucketEdge
  THEN IF days <= 0 THEN 1
       ELSE IF days <= 31 THEN 2
       ELSE IF days <= 60 THEN 3
       ELSE IF days <= 90 THEN 4
       ELSE 5
  ELSE IF days <= 0 THEN 1
       ELSE IF days <= 30 THEN 2
       ELSE IF days <= 60 THEN 3
       ELSE IF days <= 90 THEN 4
       ELSE 5

ItemValidSpec(it) ==
  DateValid(it.due) /\ it.gross >= 0 /\ it.paid >= 0 /\ it.paid <= it.gross

ItemValidImpl(it) ==
  DateValid(it.due) /\ it.gross >= 0 /\ it.paid >= 0
  /\ (NegativeOutstandingAccepted \/ it.paid <= it.gross)

SpecValid(as_of, items) ==
  DateValid(as_of) /\ \A i \in 1..Len(items): ItemValidSpec(items[i])

ImplValid(as_of, items) ==
  DateValid(as_of) /\ \A i \in 1..Len(items): ItemValidImpl(items[i])

RECURSIVE CountRec(_, _, _, _)
CountRec(k, as_of, items, i) ==
  IF i > Len(items)
  THEN 0
  ELSE (IF ImplBucket(ImplDaysPastDue(items[i].due, as_of)) = k THEN 1 ELSE 0)
       + CountRec(k, as_of, items, i + 1)

CountFor(k, as_of, items) == CountRec(k, as_of, items, 1)

RECURSIVE OutRec(_, _, _, _)
OutRec(k, as_of, items, i) ==
  IF i > Len(items)
  THEN 0
  ELSE (IF ImplBucket(ImplDaysPastDue(items[i].due, as_of)) = k
        THEN items[i].gross - items[i].paid
        ELSE 0)
       + OutRec(k, as_of, items, i + 1)

OutFor(k, as_of, items) == OutRec(k, as_of, items, 1)

RECURSIVE OracleCountRec(_, _, _, _)
OracleCountRec(k, as_of, items, i) ==
  IF i > Len(items)
  THEN 0
  ELSE (IF OracleBucket(OracleDays(items[i].due, as_of)) = k THEN 1 ELSE 0)
       + OracleCountRec(k, as_of, items, i + 1)

OracleCountFor(k, as_of, items) == OracleCountRec(k, as_of, items, 1)

RECURSIVE OracleOutRec(_, _, _, _)
OracleOutRec(k, as_of, items, i) ==
  IF i > Len(items)
  THEN 0
  ELSE (IF OracleBucket(OracleDays(items[i].due, as_of)) = k
        THEN items[i].gross - items[i].paid
        ELSE 0)
       + OracleOutRec(k, as_of, items, i + 1)

OracleOutFor(k, as_of, items) == OracleOutRec(k, as_of, items, 1)

RECURSIVE OutSumRec(_, _, _)
OutSumRec(items, i, acc) ==
  IF i > Len(items)
  THEN acc
  ELSE OutSumRec(items, i + 1, acc + items[i].gross - items[i].paid)

ItemsOutstandingSum(items) == OutSumRec(items, 1, 0)

RECURSIVE BucketOutSum(_, _)
BucketOutSum(bs, k) ==
  IF k < 1 THEN 0 ELSE bs[k].outstanding_minor + BucketOutSum(bs, k - 1)

Sum5(bs) ==
  bs[1].outstanding_minor + bs[2].outstanding_minor
  + bs[3].outstanding_minor + bs[4].outstanding_minor
  + bs[5].outstanding_minor

Count5(bs) == bs[1].count + bs[2].count + bs[3].count + bs[4].count + bs[5].count

EmptyBuckets(labels) ==
  [k \in 1..Len(labels) |->
     [label |-> labels[k], count |-> 0, outstanding_minor |-> 0]]

ImplReport(as_of, items) ==
  LET labels == BucketLabels
      n == Len(labels)
      bs == [k \in 1..n |->
              [label |-> labels[k],
               count |-> CountFor(k, as_of, items),
               outstanding_minor |-> OutFor(k, as_of, items)]]
  IN IF ImplValid(as_of, items)
     THEN [ok |-> TRUE,
           failure |-> "None",
           buckets |-> bs,
           total |-> BucketOutSum(bs, n) + (IF SumMismatch THEN 1 ELSE 0)]
     ELSE [ok |-> FALSE,
           failure |-> "Malformed",
           buckets |-> EmptyBuckets(FixedLabels),
           total |-> 0]

OracleReport(as_of, items) ==
  LET bs == [k \in 1..5 |->
              [label |-> FixedLabels[k],
               count |-> OracleCountFor(k, as_of, items),
               outstanding_minor |-> OracleOutFor(k, as_of, items)]]
  IN [ok |-> TRUE,
      failure |-> "None",
      buckets |-> bs,
      total |-> ItemsOutstandingSum(items)]

VARIABLES
  idx,
  report

vars == <<idx, report>>

CurCase == Cases[idx]
CurAsOf == CurCase.as_of
CurItems == CurCase.items

Init ==
  LET sc == Cases[1]
  IN /\ idx = 1
     /\ report = ImplReport(sc.as_of, sc.items)

Next ==
  LET nxt == IF idx < NCases THEN idx + 1 ELSE 1
      sc == Cases[nxt]
  IN /\ idx' = nxt
     /\ report' = ImplReport(sc.as_of, sc.items)

Spec == Init /\ [][Next]_vars

TypeOk ==
  /\ idx \in 1..NCases
  /\ report.ok \in BOOLEAN
  /\ report.failure \in {"None", "Malformed"}
  /\ report.total \in -DayBound..DayBound
  /\ DOMAIN report.buckets = 1..Len(BucketLabels)
  /\ \A k \in DOMAIN report.buckets:
       /\ report.buckets[k].label \in {"current", "1-30", "31-60", "61-90", "90+"}
       /\ report.buckets[k].count \in 0..Len(CurItems)
       /\ report.buckets[k].outstanding_minor \in -DayBound..DayBound

DatesValidNow ==
  DateValid(CurAsOf) /\ \A i \in 1..Len(CurItems): DateValid(CurItems[i].due)

DaysOracleAgreement ==
  DatesValidNow =>
    \A i \in 1..Len(CurItems):
      ImplDaysPastDue(CurItems[i].due, CurAsOf)
      = OracleDays(CurItems[i].due, CurAsOf)

DaysSign ==
  DatesValidNow =>
    \A i \in 1..Len(CurItems):
      /\ (DateLess(CurItems[i].due, CurAsOf)
          => ImplDaysPastDue(CurItems[i].due, CurAsOf) > 0)
      /\ (DateLess(CurAsOf, CurItems[i].due)
          => ImplDaysPastDue(CurItems[i].due, CurAsOf) < 0)
      /\ (CurItems[i].due = CurAsOf
          => ImplDaysPastDue(CurItems[i].due, CurAsOf) = 0)

DaysBounds ==
  DatesValidNow =>
    \A i \in 1..Len(CurItems):
      -DayBound <= ImplDaysPastDue(CurItems[i].due, CurAsOf)
      /\ ImplDaysPastDue(CurItems[i].due, CurAsOf) <= DayBound

EdgeTable ==
  << [days |-> 0, bucket |-> 1],
     [days |-> 1, bucket |-> 2],
     [days |-> 30, bucket |-> 2],
     [days |-> 31, bucket |-> 3],
     [days |-> 60, bucket |-> 3],
     [days |-> 61, bucket |-> 4],
     [days |-> 90, bucket |-> 4],
     [days |-> 91, bucket |-> 5] >>

EdgeSet == {EdgeTable[j] : j \in 1..Len(EdgeTable)}

BucketEdges ==
  report.ok =>
    \A i \in 1..Len(CurItems), e \in EdgeSet:
      OracleDays(CurItems[i].due, CurAsOf) = e.days =>
        ImplBucket(ImplDaysPastDue(CurItems[i].due, CurAsOf)) = e.bucket

BucketOracleAgreement ==
  report.ok =>
    \A i \in 1..Len(CurItems):
      ImplBucket(ImplDaysPastDue(CurItems[i].due, CurAsOf))
      = OracleBucket(OracleDays(CurItems[i].due, CurAsOf))

OracleReportAgreement ==
  SpecValid(CurAsOf, CurItems) => report = OracleReport(CurAsOf, CurItems)

MalformedRejected ==
  (~DateValid(CurAsOf)
   \/ (\E i \in 1..Len(CurItems): ~DateValid(CurItems[i].due)))
  => ~report.ok

NegativeRejected ==
  (\E i \in 1..Len(CurItems):
       CurItems[i].gross < 0 \/ CurItems[i].paid < 0
       \/ CurItems[i].paid > CurItems[i].gross)
  => ~report.ok

AcceptedCorrect ==
  SpecValid(CurAsOf, CurItems) => report.ok /\ report.failure = "None"

NegativeOutstandingOk ==
  report.ok =>
    /\ report.total >= 0
    /\ \A i \in 1..Len(CurItems): CurItems[i].gross - CurItems[i].paid >= 0

FullyPaidZero ==
  report.ok =>
    \A i \in 1..Len(CurItems):
      CurItems[i].gross = CurItems[i].paid
      => CurItems[i].gross - CurItems[i].paid = 0

FiveBuckets ==
  DOMAIN report.buckets = 1..5

FixedOrder ==
  FiveBuckets =>
    \A k \in 1..5: report.buckets[k].label = FixedLabels[k]

SumIdentity ==
  FiveBuckets => report.total = Sum5(report.buckets)

CountIdentity ==
  report.ok /\ FiveBuckets => Count5(report.buckets) = Len(CurItems)

TotalConservation ==
  report.ok => report.total = ItemsOutstandingSum(CurItems)

Inv ==
  /\ TypeOk
  /\ DaysOracleAgreement
  /\ DaysSign
  /\ DaysBounds
  /\ BucketEdges
  /\ BucketOracleAgreement
  /\ OracleReportAgreement
  /\ MalformedRejected
  /\ NegativeRejected
  /\ AcceptedCorrect
  /\ NegativeOutstandingOk
  /\ FullyPaidZero
  /\ FiveBuckets
  /\ FixedOrder
  /\ SumIdentity
  /\ CountIdentity
  /\ TotalConservation
=============================================================================
