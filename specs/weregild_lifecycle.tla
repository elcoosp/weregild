--------------------------- MODULE weregild_lifecycle ---------------------------
(*
  Protocol-level TLA+ model of weregild's invoice lifecycle (WER-04) and
  sequential numbering (WER-22).

  Modelled from weregild/invoice.blood:
    InvoiceStatus               Draft, Issued, Paid, Void
    Invoice.add_line/issue/pay/void
                                Draft -> Issued, Issued -> Paid,
                                Draft | Issued -> Void; Paid and Void terminal
    InvoiceBook.next_number     PREFIX-000001, PREFIX-000002, ... per book,
                                counter +1 per call, zero-padded to six digits

  Finite abstraction:
    four invoices over two books (prefixes INV and CR), at most six
    operations, counters bounded at 4, and the exact number text for
    each book and sequence position 1..4.

  Main config checks:
    TypeOk         : status, sealed set, counters and operation count stay typed
    SealedTerminal : every Paid or Void invoice stays Paid or Void
    NumberingOk    : the k-th number issued by a book is exactly
                     PREFIX-00000k, and the counter equals the count issued

  Mutants flip one flag at a time and must fail:
    AllowIllegalReopen   : Paid may reopen to Draft
    AllowVoidExit        : Void may leave to Issued
    AllowDuplicateNumber : a non-first number repeats the previous number
    AllowGap             : the counter advances by two, skipping a number
    AllowBadFormat       : emitted numbers use the wrong prefix and padding
*)
EXTENDS Naturals, Sequences, FiniteSets

CONSTANTS
  AllowIllegalReopen,
  AllowVoidExit,
  AllowDuplicateNumber,
  AllowGap,
  AllowBadFormat

Books == {1, 2}
Invoices == {1, 2, 3, 4}
Statuses == {"Draft", "Issued", "Paid", "Void"}
MaxSeq == 4
MaxOps == 6

BookOf(i) == IF i <= 2 THEN 1 ELSE 2
Prefix(b) == IF b = 1 THEN "INV" ELSE "CR"

Pad(k) ==
  CASE k = 1 -> "000001"
    [] k = 2 -> "000002"
    [] k = 3 -> "000003"
    [] k = 4 -> "000004"
    [] OTHER -> "000000"

Expected(b, k) == Prefix(b) \o "-" \o Pad(k)
BadNumber(b, k) == "X-1"

VARIABLES
  status,
  sealed,
  counters,
  log,
  ops

vars == <<status, sealed, counters, log, ops>>

TypeOk ==
  /\ status \in [Invoices -> Statuses]
  /\ sealed \subseteq Invoices
  /\ counters \in [Books -> 0..MaxSeq]
  /\ ops \in 0..MaxOps

Init ==
  /\ status = [i \in Invoices |-> "Draft"]
  /\ sealed = {}
  /\ counters = [b \in Books |-> 0]
  /\ log = <<>>
  /\ ops = 0

Issue(i) ==
  LET b == BookOf(i)
      reuse == AllowDuplicateNumber /\ counters[b] > 0
      newc == IF reuse THEN counters[b]
              ELSE counters[b] + (IF AllowGap THEN 2 ELSE 1)
      k == newc
      num == IF AllowBadFormat THEN BadNumber(b, k)
             ELSE IF reuse THEN Expected(b, counters[b])
             ELSE Expected(b, k)
  IN /\ ops < MaxOps
     /\ status[i] = "Draft"
     /\ newc <= MaxSeq
     /\ status' = [status EXCEPT ![i] = "Issued"]
     /\ counters' = [counters EXCEPT ![b] = newc]
     /\ log' = Append(log, [book |-> b, num |-> num])
     /\ sealed' = sealed
     /\ ops' = ops + 1

Pay(i) ==
  /\ ops < MaxOps
     /\ status[i] = "Issued"
     /\ status' = [status EXCEPT ![i] = "Paid"]
     /\ sealed' = sealed \cup {i}
     /\ counters' = counters
     /\ log' = log
     /\ ops' = ops + 1

Void(i) ==
  /\ ops < MaxOps
     /\ status[i] \in {"Draft", "Issued"}
     /\ status' = [status EXCEPT ![i] = "Void"]
     /\ sealed' = sealed \cup {i}
     /\ counters' = counters
     /\ log' = log
     /\ ops' = ops + 1

Reopen(i) ==
  /\ AllowIllegalReopen
  /\ ops < MaxOps
  /\ status[i] = "Paid"
  /\ status' = [status EXCEPT ![i] = "Draft"]
  /\ sealed' = sealed
  /\ counters' = counters
  /\ log' = log
  /\ ops' = ops + 1

VoidExit(i) ==
  /\ AllowVoidExit
  /\ ops < MaxOps
  /\ status[i] = "Void"
  /\ status' = [status EXCEPT ![i] = "Issued"]
  /\ sealed' = sealed
  /\ counters' = counters
  /\ log' = log
  /\ ops' = ops + 1

Next ==
  \/ \E i \in Invoices : Issue(i)
  \/ \E i \in Invoices : Pay(i)
  \/ \E i \in Invoices : Void(i)
  \/ \E i \in Invoices : Reopen(i)
  \/ \E i \in Invoices : VoidExit(i)

Spec ==
  Init /\ [][Next]_vars

SealedTerminal ==
  \A i \in sealed : status[i] \in {"Paid", "Void"}

IssuedBy(b, l) ==
  Cardinality({i \in 1..Len(l) : l[i].book = b})

NumberingOk ==
  /\ \A j \in 1..Len(log) :
       LET e == log[j]
           k == Cardinality({i \in 1..j : log[i].book = e.book})
       IN /\ e.book \in Books
          /\ e.num = Expected(e.book, k)
  /\ \A b \in Books : counters[b] = IssuedBy(b, log)

Inv ==
  /\ TypeOk
  /\ SealedTerminal
  /\ NumberingOk
=============================================================================
