--------------------------- MODULE weregild_billing_run ---------------------------
(*
  Protocol-level TLA+ model of weregild's billing run orchestrator (WER-19):
  run conservation, idempotent replay, failed runs and the key journal.

  Modelled from:
    weregild.billing/billing.blood (run: probe the journal on a clone; a
      recorded key replays the recorded invoice without mutating the book;
      otherwise draft the invoice, rebind, apply Issue under the key and
      compute totals from the resulting invoice)
    weregild/invoice.blood (InvoiceBook.apply: value-keyed journal records
      [key -> invoice]; Invoice.totals sums line nets and taxes)

  Finite abstraction:
    one book with up to three journal entries, a invoice-number sequence
    bounded at 3, two idempotency keys, three non-empty requests with fixed
    line nets/taxes, and one empty request refused as EmptyInvoice.

  Main config checks:
    Conservation      : run totals equal the sum of line nets/taxes and
                        total = subtotal + tax
    ReplayIdentical   : a replay returns the invoice recorded before the call
                        with its recorded totals
    ReplayNoMutation  : a replay mutates neither the journal nor the sequence
    FailedNoMutation  : an empty request records nothing and mints no number
    AppliedRecords    : a fresh key appends exactly one entry and advances seq
    JournalUnique     : no key appears twice in the journal
    DistinctResponses : distinct keys map to distinct invoice numbers

  Mutants flip one flag at a time and must fail:
    ReplayReissues   : a repeated key records a new duplicate-key invoice
    ReplayOverwrites : a repeated key overwrites its recorded invoice in place
    OmitTax          : run totals omit line tax
    CommitOnFailure  : a refused empty request still appends a journal entry
    PersistKey       : FALSE drops the key from the journal on apply
*)
EXTENDS Naturals, Sequences

CONSTANTS
  ReplayReissues,
  ReplayOverwrites,
  OmitTax,
  CommitOnFailure,
  PersistKey

Keys == {"k1", "k2"}
Requests == {"r1", "r2", "r3", "rEmpty"}
MaxJournal == 3
MaxSeq == 3

ReqLines(r) ==
  CASE r = "r1" -> << [net |-> 2, tax |-> 1] >>
    [] r = "r2" -> << [net |-> 4, tax |-> 0], [net |-> 3, tax |-> 1] >>
    [] r = "r3" -> << [net |-> 1, tax |-> 1] >>
    [] OTHER -> <<>>

RECURSIVE SumNets(_), SumTaxes(_)
SumNets(ls) ==
  IF Len(ls) = 0 THEN 0 ELSE Head(ls).net + SumNets(Tail(ls))
SumTaxes(ls) ==
  IF Len(ls) = 0 THEN 0 ELSE Head(ls).tax + SumTaxes(Tail(ls))

TotalsOf(lines) ==
  LET s == SumNets(lines)
      t == SumTaxes(lines)
  IN [subtotal |-> s, tax |-> t, total |-> s + t]

RunTotals(lines) ==
  LET s == SumNets(lines)
      t == IF OmitTax THEN 0 ELSE SumTaxes(lines)
  IN [subtotal |-> s, tax |-> t, total |-> s + t]

NoInvoice == [number |-> 0, lines |-> <<>>]
ZeroTotals == [subtotal |-> 0, tax |-> 0, total |-> 0]

HasKey(j, k) ==
  \E i \in 1..Len(j) : j[i].key = k

RecordedInv(j, k) ==
  IF HasKey(j, k)
  THEN LET i == CHOOSE i \in 1..Len(j) : j[i].key = k IN j[i].inv
  ELSE NoInvoice

ReplaceEntry(j, k, e) ==
  LET i == CHOOSE i \in 1..Len(j) : j[i].key = k IN [j EXCEPT ![i] = e]

VARIABLES
  journal,
  seq,
  lastResult,
  lastKey,
  lastInvoice,
  lastTotals,
  preJournal,
  preSeq

vars == <<journal, seq, lastResult, lastKey, lastInvoice, lastTotals,
          preJournal, preSeq>>

TypeOk ==
  /\ Len(journal) <= MaxJournal
  /\ seq \in 0..MaxSeq
  /\ lastResult \in {"init", "applied", "replayed", "failed"}
  /\ lastKey \in Keys \union {"none"}

Init ==
  /\ journal = <<>>
  /\ seq = 0
  /\ lastResult = "init"
  /\ lastKey = "none"
  /\ lastInvoice = NoInvoice
  /\ lastTotals = ZeroTotals
  /\ preJournal = <<>>
  /\ preSeq = 0

Run(k, r) ==
  /\ k \in Keys
  /\ r \in Requests
  /\ preJournal' = journal
  /\ preSeq' = seq
  /\ LET found == HasKey(journal, k)
         rec == RecordedInv(journal, k)
         req == ReqLines(r)
         nonEmpty == Len(req) > 0
         canGrow == Len(journal) < MaxJournal /\ seq < MaxSeq
         freshInv == [number |-> seq + 1, lines |-> req]
         entry == [key |-> k, inv |-> freshInv]
     IN
     CASE found /\ ReplayOverwrites ->
            /\ canGrow
            /\ lastResult' = "replayed"
            /\ lastKey' = k
            /\ lastInvoice' = freshInv
            /\ lastTotals' = RunTotals(req)
            /\ journal' = ReplaceEntry(journal, k, entry)
            /\ seq' = seq + 1
       [] found /\ ReplayReissues ->
            /\ canGrow
            /\ lastResult' = "replayed"
            /\ lastKey' = k
            /\ lastInvoice' = freshInv
            /\ lastTotals' = RunTotals(req)
            /\ journal' = Append(journal, entry)
            /\ seq' = seq + 1
       [] found ->
            /\ lastResult' = "replayed"
            /\ lastKey' = k
            /\ lastInvoice' = rec
            /\ lastTotals' = RunTotals(rec.lines)
            /\ journal' = journal
            /\ seq' = seq
       [] nonEmpty ->
            /\ canGrow
            /\ lastResult' = "applied"
            /\ lastKey' = k
            /\ lastInvoice' = freshInv
            /\ lastTotals' = RunTotals(req)
            /\ seq' = seq + 1
            /\ journal' = IF PersistKey THEN Append(journal, entry) ELSE journal
       [] OTHER ->
            /\ lastResult' = "failed"
            /\ lastKey' = k
            /\ lastInvoice' = NoInvoice
            /\ lastTotals' = ZeroTotals
            /\ IF CommitOnFailure
               THEN /\ canGrow
                    /\ journal' = Append(journal,
                          [key |-> k, inv |-> [number |-> seq + 1, lines |-> <<>>]])
                    /\ seq' = seq + 1
               ELSE /\ journal' = journal
                    /\ seq' = seq

Next ==
  \E k \in Keys, r \in Requests : Run(k, r)

Spec == Init /\ [][Next]_vars

JournalUnique ==
  \A i, j \in 1..Len(journal) : i < j => journal[i].key /= journal[j].key

DistinctResponses ==
  \A i, j \in 1..Len(journal) : i < j =>
    journal[i].inv.number /= journal[j].inv.number

Conservation ==
  lastResult \in {"applied", "replayed"} =>
    LET s == SumNets(lastInvoice.lines)
        t == SumTaxes(lastInvoice.lines)
    IN /\ lastTotals.subtotal = s
       /\ lastTotals.tax = t
       /\ lastTotals.total = lastTotals.subtotal + lastTotals.tax
       /\ lastTotals.total = s + t

ReplayIdentical ==
  lastResult = "replayed" =>
    /\ HasKey(preJournal, lastKey)
    /\ lastInvoice = RecordedInv(preJournal, lastKey)
    /\ lastTotals = TotalsOf(RecordedInv(preJournal, lastKey).lines)

ReplayNoMutation ==
  lastResult = "replayed" =>
    /\ journal = preJournal
    /\ seq = preSeq

FailedNoMutation ==
  lastResult = "failed" =>
    /\ journal = preJournal
    /\ seq = preSeq
    /\ lastInvoice = NoInvoice

AppliedRecords ==
  lastResult = "applied" =>
    /\ Len(journal) = Len(preJournal) + 1
    /\ journal[Len(journal)].key = lastKey
    /\ journal[Len(journal)].inv = lastInvoice
    /\ seq = preSeq + 1

Inv ==
  /\ TypeOk
  /\ JournalUnique
  /\ DistinctResponses
  /\ Conservation
  /\ ReplayIdentical
  /\ ReplayNoMutation
  /\ FailedNoMutation
  /\ AppliedRecords
==============================================================================
