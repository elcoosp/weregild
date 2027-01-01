----------------------- MODULE weregild_reconcile_match -----------------------
(*
  Protocol-level TLA+ model of weregild bank-statement reconciliation
  matching (WER-33).

  Modelled from weregild/reconcile.blood (reconcile):

    - four invoices A, B, C, D: A and B carry gross 4, C and D carry gross 7;
      A, B and C are always Issued and D is Issued, Draft, Paid or Void;
    - two incoming payments in input order, each with a reference in
      {"A", "B", "C", "D", "Z"} and an amount in {4, 7, 9};
    - the implementation scans the invoices in order for an unused Issued
      invoice whose number equals the reference and whose gross equals the
      amount (exact reference-and-amount match), and when none matches accepts
      the unique unused Issued invoice whose gross equals the amount; an
      amount that fits more than one invoice equally or fits none leaves the
      payment unmatched. Every settled invoice becomes used, so each invoice
      settles at most once, and Draft/Paid/Void invoices never settle.

  Independent oracle (never calls an implementation predicate):
    OracleExactSet and OracleAmountSet rebuild the candidate sets from
    InvoiceNumbers, IssuedSet and GrossOf by set comprehension; OracleChoose
    requires a non-empty exact set, otherwise an amount set of cardinality one,
    otherwise unmatched. OracleAgreement compares the implementation result
    sequence with the oracle result sequence for every input, and the
    OracleWrong mutant proves the oracle is not an identity copy.

  Main config checks:
    TypeOk                       : state domains and bounds
    MatchedOnlyIssued            : every settled invoice is Issued
    EachInvoiceSettledAtMostOnce : no invoice settles two payments
    EachPaymentAppliedAtMostOnce : each payment settles at most one invoice
    ExactPreference              : when an exact reference-and-amount invoice
                                   is available, the payment settles it
    AmbiguousUnmatched           : no exact match and several amount matches
                                   leaves the payment unmatched
    UnknownUnmatched             : no reference and no amount match leaves the
                                   payment unmatched
    OracleAgreement              : implementation result equals the independent
                                   oracle result
    Deterministic                : a second scan order (reverse invoices, first
                                   exact) yields the same result
    Inv                          : conjunction of the above

  Mutants flip one flag at a time and must fail:
    AmountFirst          : amount match preferred over the reference
    DuplicateSettled     : a settled invoice may settle again
    AmbiguousAccepted    : an ambiguous amount match is accepted
    UnknownMatched        : an unmatched amount is settled against invoice A
    NonIssuedSettled     : Draft/Paid/Void invoices may settle
    OracleWrong          : the independent oracle is deliberately wrong
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  AmountFirst,
  DuplicateSettled,
  AmbiguousAccepted,
  UnknownMatched,
  NonIssuedSettled,
  OracleWrong

InvoiceNumbers == {"A", "B", "C", "D"}
InvNums == <<"A", "B", "C", "D">>
InvGross == <<4, 4, 7, 7>>
GrossOf(n) == IF n = "A" \/ n = "B" THEN 4 ELSE 7
IssuedSet(st) == {"A", "B", "C"} \cup (IF st = "Issued" THEN {"D"} ELSE {})

StatusDs == <<"Issued", "Draft", "Paid", "Void">>
Refs == <<"A", "B", "C", "D", "Z">>
Amts == <<4, 7, 9>>

NS == Len(StatusDs)
NR == Len(Refs)
NM == Len(Amts)
TotalStates == NS * NR * NM * NR * NM

InputAt(i) ==
  LET is == i % NS
      ir1 == (i \div NS) % NR
      ia1 == (i \div (NS * NR)) % NM
      ir2 == (i \div (NS * NR * NM)) % NR
      ia2 == (i \div (NS * NR * NM * NR)) % NM
  IN [ statusD |-> StatusDs[is + 1],
       ref1 |-> Refs[ir1 + 1],
       amt1 |-> Amts[ia1 + 1],
       ref2 |-> Refs[ir2 + 1],
       amt2 |-> Amts[ia2 + 1] ]

(* ---------------- implementation scan predicates ---------------- *)

ImplEligible(k, used, st) ==
  /\ (InvNums[k] \notin used \/ DuplicateSettled)
  /\ (InvNums[k] \in IssuedSet(st) \/ NonIssuedSettled)

PureEligible(k, used, st) ==
  /\ InvNums[k] \notin used
  /\ InvNums[k] \in IssuedSet(st)

RECURSIVE ImplExactScan(_, _, _, _, _)
ImplExactScan(k, ref, amt, used, st) ==
  IF k > 4 THEN ""
  ELSE LET rest == ImplExactScan(k + 1, ref, amt, used, st)
       IN IF rest /= "" THEN rest
          ELSE IF ImplEligible(k, used, st)
                  /\ InvNums[k] = ref /\ InvGross[k] = amt
               THEN InvNums[k]
               ELSE ""

RECURSIVE ImplAmountScan(_, _, _, _)
ImplAmountScan(k, amt, used, st) ==
  IF k > 4 THEN ""
  ELSE LET rest == ImplAmountScan(k + 1, amt, used, st)
       IN IF rest /= "" THEN rest
          ELSE IF ImplEligible(k, used, st) /\ InvGross[k] = amt
               THEN InvNums[k]
               ELSE ""

RECURSIVE ImplAmountCount(_, _, _, _)
ImplAmountCount(k, amt, used, st) ==
  IF k > 4 THEN 0
  ELSE (IF ImplEligible(k, used, st) /\ InvGross[k] = amt THEN 1 ELSE 0)
       + ImplAmountCount(k + 1, amt, used, st)

ImplChoose(ref, amt, used, st) ==
  LET ex == ImplExactScan(1, ref, amt, used, st)
      cnt == ImplAmountCount(1, amt, used, st)
      ap == ImplAmountScan(1, amt, used, st)
  IN IF AmountFirst
     THEN IF cnt = 1 THEN ap ELSE ""
     ELSE IF ex /= "" THEN ex
          ELSE IF cnt = 1 THEN ap
               ELSE IF AmbiguousAccepted /\ cnt > 1 THEN ap
                    ELSE IF UnknownMatched /\ cnt = 0 THEN "A"
                         ELSE ""

ImplStep1(inp) == ImplChoose(inp.ref1, inp.amt1, {}, inp.statusD)
ImplStep2(inp) ==
  LET first == ImplStep1(inp)
      used == IF first = "" THEN {} ELSE {first}
  IN ImplChoose(inp.ref2, inp.amt2, used, inp.statusD)

ImplResult(inp) == <<ImplStep1(inp), ImplStep2(inp)>>

(* ---------------- independent oracle ---------------- *)

OracleExactSet(ref, amt, used, st) ==
  { n \in InvoiceNumbers :
      n \notin used /\ n \in IssuedSet(st) /\ n = ref /\ GrossOf(n) = amt }

OracleAmountSet(amt, used, st) ==
  { n \in InvoiceNumbers :
      n \notin used /\ n \in IssuedSet(st) /\ GrossOf(n) = amt }

OracleChoose(ref, amt, used, st) ==
  IF OracleExactSet(ref, amt, used, st) /= {}
  THEN (IF OracleWrong THEN "Z"
        ELSE CHOOSE n \in OracleExactSet(ref, amt, used, st) : TRUE)
  ELSE IF Cardinality(OracleAmountSet(amt, used, st)) = 1
       THEN (IF OracleWrong THEN "Z"
             ELSE CHOOSE n \in OracleAmountSet(amt, used, st) : TRUE)
       ELSE (IF OracleWrong THEN "A" ELSE "")

OracleStep1(inp) == OracleChoose(inp.ref1, inp.amt1, {}, inp.statusD)
OracleStep2(inp) ==
  LET first == OracleStep1(inp)
      used == IF first = "" THEN {} ELSE {first}
  IN OracleChoose(inp.ref2, inp.amt2, used, inp.statusD)

OracleResult(inp) == <<OracleStep1(inp), OracleStep2(inp)>>

(* ---------------- second scan order for determinism ---------------- *)

RECURSIVE AltExact(_, _, _, _, _)
AltExact(k, ref, amt, used, st) ==
  IF k < 1 THEN ""
  ELSE IF PureEligible(k, used, st)
          /\ InvNums[k] = ref /\ InvGross[k] = amt
       THEN InvNums[k]
       ELSE AltExact(k - 1, ref, amt, used, st)

RECURSIVE AltAmount(_, _, _, _)
AltAmount(k, amt, used, st) ==
  IF k < 1 THEN ""
  ELSE IF PureEligible(k, used, st) /\ InvGross[k] = amt
       THEN InvNums[k]
       ELSE AltAmount(k - 1, amt, used, st)

RECURSIVE AltCount(_, _, _, _)
AltCount(k, amt, used, st) ==
  IF k > 4 THEN 0
  ELSE (IF PureEligible(k, used, st) /\ InvGross[k] = amt THEN 1 ELSE 0)
       + AltCount(k + 1, amt, used, st)

AltChoose(ref, amt, used, st) ==
  LET ex == AltExact(4, ref, amt, used, st)
      cnt == AltCount(1, amt, used, st)
      ap == AltAmount(4, amt, used, st)
  IN IF ex /= "" THEN ex
     ELSE IF cnt = 1 THEN ap
     ELSE ""

AltStep1(inp) == AltChoose(inp.ref1, inp.amt1, {}, inp.statusD)
AltStep2(inp) ==
  LET first == AltStep1(inp)
      used == IF first = "" THEN {} ELSE {first}
  IN AltChoose(inp.ref2, inp.amt2, used, inp.statusD)

AltResult(inp) == <<AltStep1(inp), AltStep2(inp)>>

VARIABLES
  idx,
  statusD,
  ref1,
  amt1,
  ref2,
  amt2

vars == <<idx, statusD, ref1, amt1, ref2, amt2>>

Inp ==
  [ statusD |-> statusD,
    ref1 |-> ref1,
    amt1 |-> amt1,
    ref2 |-> ref2,
    amt2 |-> amt2 ]

Res == ImplResult(Inp)
ORes == OracleResult(Inp)
AltRes == AltResult(Inp)

RefOf(k) == IF k = 1 THEN Inp.ref1 ELSE Inp.ref2
AmtOf(k) == IF k = 1 THEN Inp.amt1 ELSE Inp.amt2
UsedBefore(k) ==
  IF k = 1 THEN {}
  ELSE IF Res[1] = "" THEN {}
       ELSE {Res[1]}

TypeOk ==
  /\ idx \in 0..(TotalStates - 1)
  /\ statusD \in {StatusDs[i] : i \in 1..NS}
  /\ ref1 \in {Refs[i] : i \in 1..NR}
  /\ amt1 \in {Amts[i] : i \in 1..NM}
  /\ ref2 \in {Refs[i] : i \in 1..NR}
  /\ amt2 \in {Amts[i] : i \in 1..NM}

Init ==
  LET inp == InputAt(0)
  IN /\ idx = 0
     /\ statusD = inp.statusD
     /\ ref1 = inp.ref1
     /\ amt1 = inp.amt1
     /\ ref2 = inp.ref2
     /\ amt2 = inp.amt2

Next ==
  LET nxt == (idx + 1) % TotalStates
      inp == InputAt(nxt)
  IN /\ idx' = nxt
     /\ statusD' = inp.statusD
     /\ ref1' = inp.ref1
     /\ amt1' = inp.amt1
     /\ ref2' = inp.ref2
     /\ amt2' = inp.amt2

Spec == Init /\ [][Next]_vars

MatchedOnlyIssued ==
  \A k \in 1..2 : Res[k] = "" \/ Res[k] \in IssuedSet(statusD)

EachInvoiceSettledAtMostOnce ==
  Res[1] = "" \/ Res[2] = "" \/ Res[1] /= Res[2]

EachPaymentAppliedAtMostOnce ==
  \A k \in 1..2 : Res[k] = "" \/ Res[k] \in InvoiceNumbers

ExactPreference ==
  \A k \in 1..2 :
    LET ex == OracleExactSet(RefOf(k), AmtOf(k), UsedBefore(k), statusD)
    IN ex /= {} => Res[k] \in ex

AmbiguousUnmatched ==
  \A k \in 1..2 :
    LET ex == OracleExactSet(RefOf(k), AmtOf(k), UsedBefore(k), statusD)
        am == OracleAmountSet(AmtOf(k), UsedBefore(k), statusD)
    IN (ex = {} /\ Cardinality(am) > 1) => Res[k] = ""

UnknownUnmatched ==
  \A k \in 1..2 :
    LET ex == OracleExactSet(RefOf(k), AmtOf(k), UsedBefore(k), statusD)
        am == OracleAmountSet(AmtOf(k), UsedBefore(k), statusD)
    IN (ex = {} /\ am = {}) => Res[k] = ""

OracleAgreement ==
  Res = ORes

Deterministic ==
  Res = AltRes

Inv ==
  /\ TypeOk
  /\ MatchedOnlyIssued
  /\ EachInvoiceSettledAtMostOnce
  /\ EachPaymentAppliedAtMostOnce
  /\ ExactPreference
  /\ AmbiguousUnmatched
  /\ UnknownUnmatched
  /\ OracleAgreement
  /\ Deterministic
=============================================================================
