----------------------- MODULE weregild_invoice_idempotency -----------------------
(*
  Protocol-level TLA+ model of weregild's InvoiceBook idempotency journal
  (WER-02) and cross-period rebind / numbering.

  Modelled from:
    weregild/invoice.blood   (InvoiceBook.apply, rebind, next_number,
                              from_parts journal uniqueness)
    weregild.billing/billing.blood (cross-period rebind preserving journal/seq)

  State is one invoice status (Draft / Issued / Paid / Void; has_lines and
  has_number are always true in this slice), a journal sequence of
  [key, recorded_status] entries, and the sequence counter. Each action saves
  the previous snapshot (preStatus/preJournal/preSeq) so the invariant can
  assert replay/failure/rebind behavior in the immediately following state.

  Actions:
    Apply(k, cmd): if k is in the journal, return the recorded status without
                   mutating status/journal/seq; else apply a valid command and
                   record it, or fail without recording anything.
    Rebind        : new Draft period, preserving journal and sequence.
    NextNumber    : advance the sequence by exactly one (bounded MaxSeq).

  Guards toggled by mutant configs:
    ReplayLookup         : known key returns recorded invoice unchanged;
    RecordFailed         : invalid command records nothing (main false);
    RebindKeepsJournal   : rebind preserves journal and sequence.
*)
EXTENDS Naturals, Sequences

CONSTANTS
  Keys,               \* {"k1", "k2"}
  Commands,           \* {"Issue", "Pay", "Void"}
  MaxSeq,             \* bound for NextNumber
  ReplayLookup,
  RecordFailed,
  RebindKeepsJournal

Statuses == {"Draft", "Issued", "Paid", "Void"}

Valid(c, s) ==
  IF c = "Issue" THEN s = "Draft"
  ELSE IF c = "Pay" THEN s = "Issued"
  ELSE (c = "Void" /\ (s = "Draft" \/ s = "Issued"))

NextStatus(c) ==
  IF c = "Issue" THEN "Issued"
  ELSE IF c = "Pay" THEN "Paid"
  ELSE "Void"

HasKey(j, k) ==
  \E i \in 1..Len(j) : j[i].key = k

RecStatus(j, k) ==
  IF HasKey(j, k)
  THEN LET i == CHOOSE i \in 1..Len(j) : j[i].key = k IN j[i].status
  ELSE "none"

VARIABLES
  status,
  journal,
  seq,
  lastResult,
  lastKey,
  lastStatus,
  preStatus,
  preJournal,
  preSeq

vars == <<status, journal, seq, lastResult, lastKey, lastStatus,
          preStatus, preJournal, preSeq>>

Init ==
  /\ status = "Draft"
  /\ journal = <<>>
  /\ seq = 0
  /\ lastResult = "init"
  /\ lastKey = "none"
  /\ lastStatus = "none"
  /\ preStatus = "Draft"
  /\ preJournal = <<>>
  /\ preSeq = 0

Apply(k, c) ==
  /\ k \in Keys
  /\ c \in Commands
  /\ preStatus' = status
  /\ preJournal' = journal
  /\ preSeq' = seq
  /\ LET found == HasKey(journal, k)
         ok == Valid(c, status)
         ns == NextStatus(c)
         replay == found /\ ReplayLookup
         newStatus == IF replay THEN status
                      ELSE IF ok THEN ns
                      ELSE status
         newJournal == IF replay THEN journal
                       ELSE IF ok THEN Append(journal, [key |-> k, status |-> ns])
                       ELSE IF RecordFailed THEN Append(journal, [key |-> k, status |-> status])
                       ELSE journal
         result == IF replay THEN "replayed"
                   ELSE IF ok THEN "applied"
                   ELSE "failed"
         reported == IF replay THEN RecStatus(journal, k)
                     ELSE IF ok THEN ns
                     ELSE status
     IN
     /\ status' = newStatus
     /\ journal' = newJournal
     /\ seq' = seq
     /\ lastResult' = result
     /\ lastKey' = k
     /\ lastStatus' = reported

Rebind ==
  /\ preStatus' = status
  /\ preJournal' = journal
  /\ preSeq' = seq
  /\ status' = "Draft"
  /\ journal' = IF RebindKeepsJournal THEN journal ELSE <<>>
  /\ seq' = seq
  /\ lastResult' = "rebind"
  /\ lastKey' = "none"
  /\ lastStatus' = "none"

NextNumber ==
  /\ seq < MaxSeq
  /\ preStatus' = status
  /\ preJournal' = journal
  /\ preSeq' = seq
  /\ status' = status
  /\ journal' = journal
  /\ seq' = seq + 1
  /\ lastResult' = "number"
  /\ lastKey' = "none"
  /\ lastStatus' = "none"

Next ==
  \/ \E k \in Keys : \E c \in Commands : Apply(k, c)
  \/ Rebind
  \/ NextNumber

Spec == Init /\ [][Next]_vars

JournalUnique ==
  \A i, j \in 1..Len(journal) : i /= j => journal[i].key /= journal[j].key

ReplayStatusMatches ==
  lastResult = "replayed" =>
    /\ HasKey(journal, lastKey)
    /\ lastStatus = RecStatus(journal, lastKey)

ReplayNoMutation ==
  lastResult = "replayed" =>
    /\ status = preStatus
    /\ journal = preJournal
    /\ seq = preSeq

FailedNoMutation ==
  lastResult = "failed" =>
    /\ status = preStatus
    /\ journal = preJournal
    /\ seq = preSeq

RebindPreserves ==
  lastResult = "rebind" =>
    /\ journal = preJournal
    /\ seq = preSeq

NumberStep ==
  lastResult = "number" =>
    /\ seq = preSeq + 1
    /\ status = preStatus
    /\ journal = preJournal

AppliedRecords ==
  lastResult = "applied" =>
    /\ Len(journal) = Len(preJournal) + 1
    /\ journal[Len(journal)].key = lastKey
    /\ journal[Len(journal)].status = status

Inv ==
  /\ JournalUnique
  /\ ReplayStatusMatches
  /\ ReplayNoMutation
  /\ FailedNoMutation
  /\ RebindPreserves
  /\ NumberStep
  /\ AppliedRecords
==============================================================================
