--------------------------- MODULE weregild_usage_idempotency ---------------------------
(*
  Protocol-level TLA+ model of weregild's UsageLedger.ingest (WER-13):
  event-id idempotency, payload conflict detection, counts and totals.

  Modelled from:
    weregild/usage.blood (UsageLedger.ingest: validate first; a repeated id
      with the same payload returns Duplicate without storing; a repeated id
      with a different payload returns Conflict without storing; a fresh valid
      event is appended and returns Accepted; UsageLedger.total sums the
      quantities of stored events; same_payload compares id, metric, at and
      decimal value)

  Finite abstraction:
    two event ids, two valid payloads with fixed quantities (p1 = 1, p2 = 2)
    and one invalid payload (p0 = 0, refused as NonPositiveQuantity), a
    journal of at most three [id, payload] entries, count/total counters and
    bounds MaxCount = 3, MaxTotal = 9.

  Main config checks:
    JournalIds      : every journal entry carries a valid event id
    JournalUnique   : no event id is recorded twice
    CountMatches    : count equals the number of journal entries
    TotalMatches    : total equals the sum of stored payload quantities
    AcceptedOnce    : a fresh id appends one [id, payload] entry and increments
                      count/total exactly once
    DuplicateOnce   : a duplicate event records nothing and increments nothing
    ConflictRule    : a conflict names an existing id with a different payload
                      and an invalid event cannot be accepted
    ConflictDetected: a valid existing id with a different payload yields
                      Conflict (the payload is not ignored)
    ConflictNoMut   : a conflict leaves journal, count and total unchanged
    FailedNoMutation: a failed (invalid) event records nothing

  Mutants flip one flag at a time and must fail:
    DupRecounts     : a duplicate increments count and total again
    ConflictMutates : a conflict overwrites the recorded payload and total
    IgnorePayload   : same id with a different payload is treated as Duplicate
    DropId          : an accepted event records id "none" instead of its id
    TotalDrift      : an accepted event adds quantity + 1 to the total
*)
EXTENDS Naturals, Sequences

CONSTANTS
  DupRecounts,
  ConflictMutates,
  IgnorePayload,
  PersistId,
  TotalDrift

Ids == {"e1", "e2"}
Payloads == {"p1", "p2", "p0"}
MaxJournal == 3
MaxCount == 3
MaxTotal == 9

Qty(p) ==
  IF p = "p1" THEN 1
  ELSE IF p = "p2" THEN 2
  ELSE 0

Valid(p) == Qty(p) > 0

HasId(j, k) ==
  \E i \in 1..Len(j) : j[i].id = k

RecPayload(j, k) ==
  IF HasId(j, k)
  THEN LET i == CHOOSE i \in 1..Len(j) : j[i].id = k IN j[i].payload
  ELSE "none"

ReplacePayload(j, k, p) ==
  LET i == CHOOSE i \in 1..Len(j) : j[i].id = k
  IN [j EXCEPT ![i] = [id |-> k, payload |-> p]]

RECURSIVE SumPayloads(_)
SumPayloads(j) ==
  IF Len(j) = 0 THEN 0 ELSE Qty(Head(j).payload) + SumPayloads(Tail(j))

VARIABLES
  journal,
  count,
  total,
  lastResult,
  lastId,
  lastPayload,
  preJournal,
  preCount,
  preTotal

vars == <<journal, count, total, lastResult, lastId, lastPayload,
          preJournal, preCount, preTotal>>

TypeOk ==
  /\ Len(journal) <= MaxJournal
  /\ count \in 0..MaxCount
  /\ total \in 0..MaxTotal
  /\ lastResult \in {"init", "accepted", "duplicate", "conflict", "failed"}
  /\ lastId \in Ids
  /\ lastPayload \in Payloads

Init ==
  /\ journal = <<>>
  /\ count = 0
  /\ total = 0
  /\ lastResult = "init"
  /\ lastId = "e1"
  /\ lastPayload = "p1"
  /\ preJournal = <<>>
  /\ preCount = 0
  /\ preTotal = 0

Ingest(i, p) ==
  /\ i \in Ids
  /\ p \in Payloads
  /\ preJournal' = journal
  /\ preCount' = count
  /\ preTotal' = total
  /\ lastId' = i
  /\ lastPayload' = p
  /\ LET found == HasId(journal, i)
         same == found /\ RecPayload(journal, i) = p
         oldPayload == RecPayload(journal, i)
         canGrow == Len(journal) < MaxJournal /\ count < MaxCount
     IN
     CASE ~Valid(p) ->
            /\ lastResult' = "failed"
            /\ journal' = journal
            /\ count' = count
            /\ total' = total
       [] found /\ same ->
            /\ lastResult' = "duplicate"
            /\ journal' = journal
            /\ count' = IF DupRecounts THEN count + 1 ELSE count
            /\ total' = IF DupRecounts THEN total + Qty(p) ELSE total
       [] found /\ ~same /\ IgnorePayload ->
            /\ lastResult' = "duplicate"
            /\ journal' = journal
            /\ count' = count
            /\ total' = total
       [] found /\ ~same ->
            /\ lastResult' = "conflict"
            /\ journal' = IF ConflictMutates
                          THEN ReplacePayload(journal, i, p)
                          ELSE journal
            /\ count' = count
            /\ total' = IF ConflictMutates
                        THEN total - Qty(oldPayload) + Qty(p)
                        ELSE total
       [] OTHER ->
            /\ canGrow
            /\ lastResult' = "accepted"
            /\ journal' = Append(journal,
                 [id |-> IF PersistId THEN i ELSE "none", payload |-> p])
            /\ count' = count + 1
            /\ total' = IF TotalDrift THEN total + Qty(p) + 1
                        ELSE total + Qty(p)

Next ==
  \E i \in Ids, p \in Payloads : Ingest(i, p)

Spec == Init /\ [][Next]_vars

JournalIds ==
  \A k \in 1..Len(journal) : journal[k].id \in Ids

JournalUnique ==
  \A a, b \in 1..Len(journal) : a < b => journal[a].id /= journal[b].id

CountMatches ==
  count = Len(journal)

TotalMatches ==
  total = SumPayloads(journal)

AcceptedOnce ==
  lastResult = "accepted" =>
    /\ ~HasId(preJournal, lastId)
    /\ Valid(lastPayload)
    /\ Len(journal) = Len(preJournal) + 1
    /\ journal[Len(journal)].id = lastId
    /\ journal[Len(journal)].payload = lastPayload
    /\ count = preCount + 1
    /\ total = preTotal + Qty(lastPayload)

DuplicateOnce ==
  lastResult = "duplicate" =>
    /\ Valid(lastPayload)
    /\ HasId(preJournal, lastId)
    /\ RecPayload(preJournal, lastId) = lastPayload
    /\ journal = preJournal
    /\ count = preCount
    /\ total = preTotal

ConflictRule ==
  lastResult = "conflict" =>
    /\ Valid(lastPayload)
    /\ HasId(preJournal, lastId)
    /\ RecPayload(preJournal, lastId) /= lastPayload

ConflictDetected ==
  (Valid(lastPayload) /\ HasId(preJournal, lastId)
   /\ RecPayload(preJournal, lastId) /= lastPayload) =>
    lastResult = "conflict"

ConflictNoMutation ==
  lastResult = "conflict" =>
    /\ journal = preJournal
    /\ count = preCount
    /\ total = preTotal

FailedNoMutation ==
  lastResult = "failed" =>
    /\ ~Valid(lastPayload)
    /\ journal = preJournal
    /\ count = preCount
    /\ total = preTotal

Inv ==
  /\ TypeOk
  /\ JournalIds
  /\ JournalUnique
  /\ CountMatches
  /\ TotalMatches
  /\ AcceptedOnce
  /\ DuplicateOnce
  /\ ConflictRule
  /\ ConflictDetected
  /\ ConflictNoMutation
  /\ FailedNoMutation
==============================================================================
