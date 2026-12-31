----------------------- MODULE weregild_refund -----------------------
(*
  Protocol-level TLA+ model of weregild's refund ledger (WER-36).

  Modelled from weregild/reconcile.blood (refund, refund_recorded):
    refund lowers one settlement's paid amount by the refunded amount and
    raises its outstanding amount by the same, re-validates the whole prior
    journal, and refuses a zero or negative refund, an unknown invoice and a
    refund larger than was paid, leaving the state unchanged.
    refund_recorded appends a RefundRecord [invoice, amount, reason, date] to
    the refund list and refuses the whole call on an invalid record or a
    failed refund, recording nothing.

  Finite abstraction:
    two invoices starting fully paid (gross 4 and 3 minor units, paid = gross,
    outstanding = 0), a carried unapplied total of 2, refund requests over
    invoice identifiers {0 (unknown), 1, 2} with amounts 1..4, two reason
    tokens and one date token, and a refund record list bounded at 3 entries.

  Main config checks:
    Conservation    : gross(i) = paid[i] + outstanding[i] always
    RefundBound     : 0 <= paid[i] <= gross(i) and 0 <= outstanding[i] <= gross(i)
    MonotonicPaid   : a successful refund never increases paid
    RecordConsistent: for every invoice, the sum of recorded refund amounts
                      equals gross(i) - paid[i]
    AppendOnly      : the refund list only grows and keeps every prior entry
    FailedNoMutation: a refused refund (unknown invoice, over-refund, full
                      list) leaves paid, outstanding, unapplied and the
                      refund list unchanged
    UnappliedCarried: the unapplied total is carried unchanged

  Mutants flip one flag at a time and must fail:
    RefundNoLower   : a refund records and raises outstanding without
                      lowering paid (breaks conservation)
    AllowNegPaid    : a refund larger than paid is accepted (breaks the bound)
    RecordOnFail    : a failed refund still appends a record
    NoOutstanding   : a refund lowers paid without raising outstanding
                      (breaks conservation)
*)
EXTENDS Naturals, Sequences, FiniteSets

CONSTANTS
  RefundNoLower,
  AllowNegPaid,
  RecordOnFail,
  NoOutstanding

Invoices == {1, 2}
ReqRefs == {0, 1, 2}
Amounts == 1..4
Reasons == {"r1", "r2"}
Dates == {"2026-01-01"}
MaxRefunds == 3
InitUnapplied == 2

Gross(i) ==
  IF i = 1 THEN 4 ELSE 3

Records == { [inv |-> r, amt |-> a, reason |-> rs, date |-> dt] :
               r \in ReqRefs, a \in Amounts, rs \in Reasons, dt \in Dates }

VARIABLES
  paid,
  outstanding,
  unapplied,
  refunds,
  lastStatus,
  prePaid,
  preOutstanding,
  preUnapplied,
  preRefunds

vars == <<paid, outstanding, unapplied, refunds, lastStatus,
          prePaid, preOutstanding, preUnapplied, preRefunds>>

TypeOk ==
  /\ paid \in [Invoices -> (0 - 8)..20]
  /\ outstanding \in [Invoices -> (0 - 8)..20]
  /\ unapplied \in 0..10
  /\ refunds \in Seq(Records)
  /\ Len(refunds) <= MaxRefunds
  /\ lastStatus \in {"init", "ok", "failed"}
  /\ preRefunds \in Seq(Records)

Init ==
  /\ paid = [i \in Invoices |-> Gross(i)]
  /\ outstanding = [i \in Invoices |-> 0]
  /\ unapplied = InitUnapplied
  /\ refunds = <<>>
  /\ lastStatus = "init"
  /\ prePaid = paid
  /\ preOutstanding = outstanding
  /\ preUnapplied = unapplied
  /\ preRefunds = refunds

RECURSIVE SumFor(_, _)
SumFor(seq, i) ==
  IF Len(seq) = 0 THEN 0
  ELSE (IF Head(seq).inv = i THEN Head(seq).amt ELSE 0) + SumFor(Tail(seq), i)

Refund(req, a, rs, dt) ==
  LET rec == [inv |-> req, amt |-> a, reason |-> rs, date |-> dt]
      enough == req /= 0 /\ (AllowNegPaid \/ a <= paid[req])
      ok == enough /\ Len(refunds) < MaxRefunds
  IN /\ prePaid' = paid
     /\ preOutstanding' = outstanding
     /\ preUnapplied' = unapplied
     /\ preRefunds' = refunds
     /\ IF ok
        THEN /\ lastStatus' = "ok"
             /\ paid' = IF RefundNoLower
                        THEN paid
                        ELSE [paid EXCEPT ![req] = paid[req] - a]
             /\ outstanding' = IF NoOutstanding
                               THEN outstanding
                               ELSE [outstanding EXCEPT ![req] = outstanding[req] + a]
             /\ unapplied' = unapplied
             /\ refunds' = Append(refunds, rec)
        ELSE /\ lastStatus' = "failed"
             /\ paid' = paid
             /\ outstanding' = outstanding
             /\ unapplied' = unapplied
             /\ refunds' = IF RecordOnFail /\ Len(refunds) < MaxRefunds
                           THEN Append(refunds, rec)
                           ELSE refunds

Next ==
  \E req \in ReqRefs, a \in Amounts, rs \in Reasons, dt \in Dates:
    Refund(req, a, rs, dt)

Spec == Init /\ [][Next]_vars

Conservation ==
  \A i \in Invoices: Gross(i) = paid[i] + outstanding[i]

RefundBound ==
  \A i \in Invoices:
    /\ 0 <= paid[i] /\ paid[i] <= Gross(i)
    /\ 0 <= outstanding[i] /\ outstanding[i] <= Gross(i)

MonotonicPaid ==
  lastStatus = "ok" =>
    \A i \in Invoices: paid[i] <= prePaid[i]

RecordConsistent ==
  \A i \in Invoices: SumFor(refunds, i) = Gross(i) - paid[i]

AppendOnly ==
  /\ Len(preRefunds) <= Len(refunds)
  /\ \A k \in 1..Len(preRefunds): refunds[k] = preRefunds[k]

FailedNoMutation ==
  lastStatus = "failed" =>
    /\ paid = prePaid
    /\ outstanding = preOutstanding
    /\ unapplied = preUnapplied
    /\ refunds = preRefunds

UnappliedCarried ==
  unapplied = InitUnapplied

Inv ==
  /\ TypeOk
  /\ Conservation
  /\ RefundBound
  /\ MonotonicPaid
  /\ RecordConsistent
  /\ AppendOnly
  /\ FailedNoMutation
  /\ UnappliedCarried
=============================================================================
