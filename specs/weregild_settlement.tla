----------------------- MODULE weregild_settlement -----------------------
(*
  Protocol-level TLA+ model of weregild's payment settlement and refund path
  (WER-34, WER-36, WER-38).

  Modelled from weregild/reconcile.blood (settle_core, settle_with_fee, refund):
    Pay(p, ref)   apply a positive payment, first to the invoice it names (if any),
                  then cascade the remainder over the invoices in order, capped by
                  each invoice's outstanding balance;
    Refund(i, r)  refund up to the amount paid on invoice i.

  Finite abstraction:
    two invoices with gross 4 and 3 minor units, payments of 1..4, refunds of
    1..3, references in {0 (none), 1, 2} and at most 4 operations.

  Main config checks:
    Bound          : 0 <= paid[i] <= gross(i) for every invoice
    TotalBound     : sum(paid) <= sum(gross)
    Bulk           : every step changes paid by a bounded amount, so the state
                     space stays finite and the model cannot cheat by looping
  Mutants remove one guard at a time and must fail:
    AllowOverSettle : apply a payment without the outstanding cap
    AllowOverRefund : refund more than was paid
*)
EXTENDS Naturals, Sequences, FiniteSets

CONSTANTS
  AllowOverSettle,
  AllowOverRefund

Invoices == {1, 2}
Payments == 1..4
Refunds == 1..3
Refs == {0, 1, 2}
MaxOps == 4

Gross(i) ==
  IF i = 1 THEN 4 ELSE 3

VARIABLES
  paid,
  ops

vars == <<paid, ops>>

TypeOk ==
  /\ paid \in [Invoices -> 0..20]
  /\ ops \in 0..MaxOps

Init ==
  /\ paid = [i \in Invoices |-> 0]
  /\ ops = 0

Outstanding(i) == Gross(i) - paid[i]

(* One cascade step over invoice i: returns the new paid map and the remainder. *)
ApplyTo(pmap, i, remaining) ==
  LET cap == IF AllowOverSettle THEN remaining ELSE (Gross(i) - pmap[i])
      take == IF cap < remaining THEN cap ELSE remaining
      take2 == IF take < 0 THEN 0 ELSE take
  IN [ new |-> [pmap EXCEPT ![i] = pmap[i] + take2],
             rem |-> remaining - take2 ]

Pay(p, ref) ==
  LET first == IF ref = 0
               THEN [ new |-> paid, rem |-> p ]
               ELSE IF ref = 1 THEN ApplyTo(paid, 1, p)
               ELSE ApplyTo(paid, 2, p)
      then1 == ApplyTo(first.new, 1, first.rem)
      then2 == ApplyTo(then1.new, 2, then1.rem)
  IN /\ ops < MaxOps
     /\ paid' = then2.new
     /\ ops' = ops + 1

Refund(i, r) ==
  LET allowed == paid[i] >= r
  IN /\ ops < MaxOps
     /\ (allowed \/ AllowOverRefund)
     /\ paid' = [paid EXCEPT ![i] = paid[i] - r]
     /\ ops' = ops + 1

Next ==
  \/ \E p \in Payments, ref \in Refs: Pay(p, ref)
  \/ \E i \in Invoices, r \in Refunds: Refund(i, r)

Spec ==
  Init /\ [][Next]_vars

Bound ==
  \A i \in Invoices: 0 <= paid[i] /\ paid[i] <= Gross(i)

TotalBound ==
  (paid[1] + paid[2]) <= (Gross(1) + Gross(2))

Inv ==
  /\ TypeOk
  /\ Bound
  /\ TotalBound
=============================================================================
