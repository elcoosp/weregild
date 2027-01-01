----------------------- MODULE weregild_credit_conservation -----------------------
(*
  Protocol-level TLA+ model of weregild's credit-note arithmetic and cumulative
  over-credit bound (WER-29).

  Modelled from weregild/credit.blood:
    CreditNote.totals reuses Invoice.totals: subtotal = sum(line net),
    tax = sum(line tax), total = subtotal + tax in minor units;
    CreditLedger.apply credits an issued note only while the cumulative gross
    credited against its invoice stays at or below that invoice's gross; an
    over-credit fails OverCredit and a refused credit records nothing.

  Finite abstraction:
    two invoices with gross caps 4 and 3 minor units; four finite notes with
    line nets and taxes; a journal bounded to four entries. Each step picks one
    note by key, records the previous (credited, journal) snapshot, and applies
    one of: fresh credit, idempotent replay, OverCredit refusal, or journal-full
    stop. The inclusive arithmetic is checked against an independent oracle that
    sums each line's net + tax and all line taxes, then derives subtotal.

  Main config checks:
    NoteConservation  : total = subtotal + tax for every note
    OracleAgreement   : implementation subtotal/tax/total equal the independent
                        oracle for every note
    Bound             : credited[invoice] <= true gross for every invoice
    JournalConsistent : credited[invoice] = sum of its journal note totals
    NoDuplicateKeys   : an idempotency key appears at most once in the journal
    OverCreditNoChange: an OverCredit refusal leaves credited and journal unchanged
    ReplayNoChange    : a replayed key leaves credited and journal unchanged
    FullNoChange      : a full journal leaves credited and journal unchanged
    OverCreditMeans   : an OverCredit outcome means the attempt crossed the gross

  Mutants flip one flag at a time and must fail:
    AllowOverCredit  : accept a credit past the gross bound
    BoundOffByOne    : the cumulative bound is off by one (accepts gross + 1)
    RecordOnFailure  : a refused credit appends a journal entry
    DuplicateCredit  : a repeated key credits again instead of replaying
    TaxNotSummed     : tax is 0 instead of the sum of line taxes
    WrongOracle      : the independent oracle is off by one (non-identity oracle)
*)
EXTENDS Naturals, Sequences, FiniteSets

CONSTANTS
  AllowOverCredit,
  BoundOffByOne,
  RecordOnFailure,
  DuplicateCredit,
  TaxNotSummed,
  WrongOracle

Invoices == {1, 2}

TrueGross(i) ==
  IF i = 1 THEN 4 ELSE 3

Line(net, tax) ==
  [net |-> net, tax |-> tax]

Note(id, key, inv, lines) ==
  [id |-> id, key |-> key, inv |-> inv, lines |-> lines]

Notes ==
  << Note(1, "K1", 1, <<Line(1, 1)>>),
     Note(2, "K2", 1, <<Line(2, 1)>>),
     Note(3, "K3", 2, <<Line(2, 1)>>),
     Note(4, "K4", 2, <<Line(3, 1)>>) >>

NNotes == Len(Notes)

NoteAt(id) == Notes[id]

Entries == { [key |-> Notes[id].key, id |-> id] : id \in 1..NNotes }

MaxJournal == 4

RECURSIVE SumNet(_), SumTax(_)
SumNet(seq) ==
  IF Len(seq) = 0 THEN 0
  ELSE Head(seq).net + SumNet(Tail(seq))
SumTax(seq) ==
  IF Len(seq) = 0 THEN 0
  ELSE Head(seq).tax + SumTax(Tail(seq))

ImplSubtotal(n) == SumNet(n.lines)
ImplTax(n) == IF TaxNotSummed THEN 0 ELSE SumTax(n.lines)
ImplTotal(n) == ImplSubtotal(n) + ImplTax(n)

RECURSIVE SumLineTotals(_), SumLineTaxes(_)
SumLineTotals(seq) ==
  IF Len(seq) = 0 THEN 0
  ELSE (Head(seq).net + Head(seq).tax) + SumLineTotals(Tail(seq))
SumLineTaxes(seq) ==
  IF Len(seq) = 0 THEN 0
  ELSE Head(seq).tax + SumLineTaxes(Tail(seq))

OracleTax(n) == SumLineTaxes(n.lines)
OracleTotal(n) == SumLineTotals(n.lines) + (IF WrongOracle THEN 1 ELSE 0)
OracleSubtotal(n) == OracleTotal(n) - OracleTax(n)

VARIABLES
  credited,
  journal,
  prevCredited,
  prevJournal,
  attempt,
  outcome

vars == <<credited, journal, prevCredited, prevJournal, attempt, outcome>>

TypeOk ==
  /\ credited \in [Invoices -> 0..20]
  /\ prevCredited \in [Invoices -> 0..20]
  /\ journal \in Seq(Entries)
  /\ prevJournal \in Seq(Entries)
  /\ Len(journal) <= MaxJournal
  /\ Len(prevJournal) <= MaxJournal
  /\ attempt \in 0..NNotes
  /\ outcome \in {"None", "Applied", "Replayed", "OverCredit", "Full"}

Init ==
  /\ credited = [i \in Invoices |-> 0]
  /\ journal = <<>>
  /\ prevCredited = credited
  /\ prevJournal = journal
  /\ attempt = 0
  /\ outcome = "None"

UsedKey(k) ==
  \E idx \in 1..Len(journal): journal[idx].key = k

Next ==
  \E id \in 1..NNotes:
    LET n == NoteAt(id)
        used == UsedKey(n.key)
        next == credited[n.inv] + ImplTotal(n)
        over == IF BoundOffByOne
                THEN next > TrueGross(n.inv) + 1
                ELSE next > TrueGross(n.inv)
    IN /\ prevCredited' = credited
       /\ prevJournal' = journal
       /\ attempt' = id
       /\ IF used /\ ~DuplicateCredit
          THEN /\ outcome' = "Replayed"
               /\ UNCHANGED credited
               /\ UNCHANGED journal
          ELSE IF over /\ ~AllowOverCredit
          THEN /\ outcome' = "OverCredit"
               /\ UNCHANGED credited
               /\ IF RecordOnFailure /\ Len(journal) < MaxJournal
                  THEN journal' = Append(journal, [key |-> n.key, id |-> id])
                  ELSE UNCHANGED journal
          ELSE IF Len(journal) < MaxJournal
          THEN /\ outcome' = "Applied"
               /\ credited' = [credited EXCEPT ![n.inv] = next]
               /\ journal' = Append(journal, [key |-> n.key, id |-> id])
          ELSE /\ outcome' = "Full"
               /\ UNCHANGED credited
               /\ UNCHANGED journal

Spec ==
  Init /\ [][Next]_vars

NoteConservation ==
  \A id \in 1..NNotes:
    ImplTotal(NoteAt(id)) = ImplSubtotal(NoteAt(id)) + ImplTax(NoteAt(id))

OracleAgreement ==
  \A id \in 1..NNotes:
    /\ ImplSubtotal(NoteAt(id)) = OracleSubtotal(NoteAt(id))
    /\ ImplTax(NoteAt(id)) = OracleTax(NoteAt(id))
    /\ ImplTotal(NoteAt(id)) = OracleTotal(NoteAt(id))

Bound ==
  \A i \in Invoices: credited[i] <= TrueGross(i)

RECURSIVE SumJournal(_, _)
SumJournal(seq, i) ==
  IF Len(seq) = 0 THEN 0
  ELSE (IF Notes[Head(seq).id].inv = i THEN ImplTotal(Notes[Head(seq).id]) ELSE 0)
       + SumJournal(Tail(seq), i)

JournalConsistent ==
  \A i \in Invoices: credited[i] = SumJournal(journal, i)

NoDuplicateKeys ==
  \A x, y \in 1..Len(journal): x < y => journal[x].key # journal[y].key

OverCreditNoChange ==
  outcome = "OverCredit" =>
    credited = prevCredited /\ journal = prevJournal

ReplayNoChange ==
  outcome = "Replayed" =>
    credited = prevCredited /\ journal = prevJournal

FullNoChange ==
  outcome = "Full" =>
    credited = prevCredited /\ journal = prevJournal

OverCreditMeans ==
  outcome = "OverCredit" =>
    prevCredited[NoteAt(attempt).inv] + ImplTotal(NoteAt(attempt))
      > TrueGross(NoteAt(attempt).inv)

Inv ==
  /\ TypeOk
  /\ NoteConservation
  /\ OracleAgreement
  /\ Bound
  /\ JournalConsistent
  /\ NoDuplicateKeys
  /\ OverCreditNoChange
  /\ ReplayNoChange
  /\ FullNoChange
  /\ OverCreditMeans
=============================================================================
