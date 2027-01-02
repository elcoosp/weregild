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

  Independent oracle (ORACLE-BEGIN/ORACLE-END block):
    the block owns its own invoice set (OInv), its own unary gross table
    (OGross1, OGross2, OGross), its own capped take and reference-first cascade
    (ORoom, OTake, OPayStep, OAfterPay) and its own refund rule (OAfterRefund).
    It calls no implementation helper, reads no implementation state and uses
    no mutant flag, and contains neither \div nor %.

  Main config checks against the independent oracle:
    Bound             : 0 <= paid[i] <= gross(i) for every invoice
    TotalBound        : sum(paid) <= sum(gross)
    OracleAgreement   : the implementation balances equal the oracle balances
                        recomputed from the same operation inputs
                        (oracle-load-bearing-clause)

  Mutants flip one flag at a time and must fail:
    AllowOverSettle   : apply a payment without the outstanding cap
    AllowOverRefund   : refund more than was paid
    IgnoreReference   : ignore the named reference, always cascade from invoice 1
    WrongCascadeOrder : cascade invoices 2 then 1 instead of 1 then 2
    DropRemainder     : stop cascading after invoice 1, dropping any remainder
*)
EXTENDS Naturals, Sequences, FiniteSets

CONSTANTS
  AllowOverSettle,
  AllowOverRefund,
  IgnoreReference,
  WrongCascadeOrder,
  DropRemainder

Invoices == {1, 2}
Payments == 1..4
Refunds == 1..3
Refs == {0, 1, 2}
MaxOps == 4

Gross(i) ==
  IF i = 1 THEN 4 ELSE 3

(* ORACLE-BEGIN *)
(* Independent settlement oracle: its own unary gross table, capped take,
   reference-first cascade and refund rule. By construction this block calls no
   implementation helper, reads no implementation state, uses no mutant flag and
   contains neither \div nor %. *)

OInv == {1, 2}

OGross1 == 4
OGross2 == 3

OGross(i) == IF i = 1 THEN OGross1 ELSE OGross2

ORoom(m, i) == OGross(i) - m[i]

OTake(m, i, r) ==
  LET room == ORoom(m, i)
      t == IF room < r THEN room ELSE r
      t2 == IF t < 0 THEN 0 ELSE t
  IN [ bal |-> [m EXCEPT ![i] = m[i] + t2], left |-> r - t2 ]

OPayStep(m, p, ref) ==
  LET start == IF ref = 0 THEN [ bal |-> m, left |-> p ]
               ELSE OTake(m, ref, p)
      a == OTake(start.bal, 1, start.left)
      b == OTake(a.bal, 2, a.left)
  IN b.bal

OAfterPay(m, p, ref) == OPayStep(m, p, ref)

OAfterRefund(m, i, r) ==
  IF m[i] >= r THEN [m EXCEPT ![i] = m[i] - r] ELSE m

OAgrees(m1, m2) == \A i \in OInv : m1[i] = m2[i]
(* ORACLE-END *)

VARIABLES
  paid,
  oPaid,
  ops

vars == <<paid, oPaid, ops>>

TypeOk ==
  /\ paid \in [Invoices -> 0..20]
  /\ oPaid \in [Invoices -> 0..20]
  /\ ops \in 0..MaxOps

Init ==
  /\ paid = [i \in Invoices |-> 0]
  /\ oPaid = [i \in Invoices |-> 0]
  /\ ops = 0

Outstanding(i) == Gross(i) - paid[i]

(* One cascade step over invoice i: returns the new paid map and the remainder. *)
ApplyTo(pmap, i, remaining) ==
  LET cap == IF AllowOverSettle THEN remaining ELSE (Gross(i) - pmap[i])
      take == IF cap < remaining THEN cap ELSE remaining
      take2 == IF take < 0 THEN 0 ELSE take
  IN [ new |-> [pmap EXCEPT ![i] = pmap[i] + take2],
             rem |-> remaining - take2 ]

ImplFirst(p, ref) ==
  IF (ref = 0) \/ IgnoreReference
  THEN [ new |-> paid, rem |-> p ]
  ELSE ApplyTo(paid, ref, p)

ImplAfterPay(p, ref) ==
  LET first == ImplFirst(p, ref)
      s1 == ApplyTo(first.new, 1, first.rem)
      s2 == ApplyTo(s1.new, 2, s1.rem)
      t2 == ApplyTo(first.new, 2, first.rem)
      t1 == ApplyTo(t2.new, 1, t2.rem)
  IN IF DropRemainder THEN s1.new
     ELSE IF WrongCascadeOrder THEN t1.new
     ELSE s2.new

ImplAfterRefund(i, r) ==
  [paid EXCEPT ![i] = paid[i] - r]

Next ==
  \/ \E p \in Payments, ref \in Refs :
       /\ ops < MaxOps
       /\ paid' = ImplAfterPay(p, ref)
       /\ oPaid' = OAfterPay(oPaid, p, ref)
       /\ ops' = ops + 1
  \/ \E i \in Invoices, r \in Refunds :
       /\ ops < MaxOps
       /\ (AllowOverRefund \/ paid[i] >= r)
       /\ paid' = ImplAfterRefund(i, r)
       /\ oPaid' = OAfterRefund(oPaid, i, r)
       /\ ops' = ops + 1

Spec ==
  Init /\ [][Next]_vars

Bound ==
  \A i \in Invoices: 0 <= paid[i] /\ paid[i] <= Gross(i)

TotalBound ==
  (paid[1] + paid[2]) <= (Gross(1) + Gross(2))

OracleAgreement == OAgrees(paid, oPaid)

Inv ==
  /\ TypeOk
  /\ Bound
  /\ TotalBound
  (* oracle-load-bearing-clause *)
  /\ OracleAgreement
=============================================================================
