----------------------- MODULE weregild_credit_number -----------------------
(*
  Protocol-level TLA+ model of weregild's credit-note numbering and idempotency
  (WER-30).

  Modelled from weregild/credit.blood:
    CreditLedger.next_number advances the ledger counter by exactly one and
    returns PREFIX-000001, PREFIX-000002, ... (zero-padded to six digits).
    CreditLedger.apply looks up the idempotency key first: a used key replays
    the recorded note with no state change; otherwise a fresh, positive,
    in-bound note is recorded and credited, and a refused credit records
    nothing, leaving totals, journal and counter unchanged.

  Finite abstraction:
    one ledger with counter seq bounded at MaxSeq = 5, issued number history,
    two invoices with gross cap 4, two idempotency keys, credit amounts {0,1,2}
    (0 is refused), at most MaxJournal = 4 journal entries and MaxOps = 4
    operations, plus an outcome log recording each command's before/after
    fingerprints (seq, journal length, total credited).

  Independent numbering oracle:
    OracleFormat builds the body by repeated division by ten (Digits), then
    prepends Repeat("0", 6 - Len(Digits(n))) and joins through a digit string
    table. The implementation path ImplBodyW instead splits six fixed decimal
    positions by powers of ten. WrongOracle shifts the oracle by one, showing
    the agreement invariants are not an identity copy.

  Main config checks:
    TypeOk            : bounded domains of every ledger variable and outcome
    SequentialGapFree : seq = Len(issued) and the j-th issued number equals the
                        oracle number for position j (gap-free, sequential)
    NoDuplicates      : no issued number repeats
    CounterMatchesNumber : counter = issued count and last issued = format(seq)
    OracleAgreement   : implementation format equals the independent oracle
    WidthBound        : six-digit zero padding and widening above 999,999
    NoDuplicateKeys   : an idempotency key appears at most once in the journal
    ReplayReturnsOriginal : a replayed key returns its original recorded note
    ReplayNoMutation  : a replay leaves counter, journal and totals unchanged
    FailedNoMutation  : a refused credit leaves counter, journal and totals
                        unchanged
    JournalConsistent : per invoice credited total = sum of journal amounts

  Mutants flip one flag at a time and must fail:
    DuplicateKeyNewNote : a repeated key records a new note instead of replaying
    FailedCreditMutates : a refused credit increments the counter
    GapNumber           : next_number advances the counter by two, skipping a number
    DuplicateNumber     : a non-first issuance repeats the previous number
    WrongPadding        : the body is zero-padded to five digits instead of six
    WrongOracle         : the oracle itself is off by one
*)
EXTENDS Naturals, Sequences, FiniteSets

CONSTANTS
  DuplicateKeyNewNote,
  FailedCreditMutates,
  GapNumber,
  DuplicateNumber,
  WrongPadding,
  WrongOracle

Prefix == "CN"
Invoices == {1, 2}
Keys == {1, 2}
Amounts == {0, 1, 2}
NoteNos == 1..5
Cap == 4
MaxSeq == 5
MaxJournal == 4
MaxOps == 4
MaxCred == 2 * Cap

DigitStr(d) ==
  CASE d = 0 -> "0"
    [] d = 1 -> "1"
    [] d = 2 -> "2"
    [] d = 3 -> "3"
    [] d = 4 -> "4"
    [] d = 5 -> "5"
    [] d = 6 -> "6"
    [] d = 7 -> "7"
    [] d = 8 -> "8"
    [] d = 9 -> "9"
    [] OTHER -> "?"

RECURSIVE FixedDigits(_, _)
FixedDigits(n, w) ==
  IF w = 1 THEN << n % 10 >>
  ELSE Append(FixedDigits(n \div 10, w - 1), n % 10)

RECURSIVE Digits(_)
Digits(n) ==
  IF n < 10 THEN <<n>>
  ELSE Append(Digits(n \div 10), n % 10)

RECURSIVE JoinDRec(_)
JoinDRec(ds) ==
  IF Len(ds) = 0 THEN ""
  ELSE DigitStr(Head(ds)) \o JoinDRec(Tail(ds))

RECURSIVE Repeat(_, _)
Repeat(s, k) ==
  IF k <= 0 THEN ""
  ELSE s \o Repeat(s, k - 1)

RECURSIVE Pow10(_)
Pow10(k) ==
  IF k = 0 THEN 1
  ELSE 10 * Pow10(k - 1)

(* Implementation: six fixed decimal positions split by powers of ten. *)
ImplBodyW(n, w) ==
  IF n < Pow10(w)
  THEN JoinDRec(FixedDigits(n, w))
  ELSE JoinDRec(Digits(n))

ImplFormat(n) ==
  Prefix \o "-" \o ImplBodyW(n, IF WrongPadding THEN 5 ELSE 6)

(* Independent oracle: repeated division by ten, then left-pad to six. *)
OracleBody(n) ==
  LET ds == Digits(n)
  IN IF Len(ds) < 6
     THEN Repeat("0", 6 - Len(ds)) \o JoinDRec(ds)
     ELSE JoinDRec(ds)

OracleFormat(n) ==
  LET k == IF WrongOracle THEN n + 1 ELSE n
  IN Prefix \o "-" \o OracleBody(k)

Entries == {[key |-> k, inv |-> i, amt |-> a, note |-> n] :
             k \in Keys, i \in Invoices, a \in Amounts, n \in NoteNos}

Outcomes == {[kind |-> t, key |-> k, note |-> n, sb |-> s1, sa |-> s2,
              jb |-> j1, ja |-> j2, cb |-> c1, ca |-> c2] :
              t \in {"applied", "replayed", "refused", "numbered"},
              k \in 0..2, n \in 0..MaxSeq, s1 \in 0..MaxSeq, s2 \in 0..MaxSeq,
              j1 \in 0..MaxJournal, j2 \in 0..MaxJournal,
              c1 \in 0..MaxCred, c2 \in 0..MaxCred}

VARIABLES
  seq,
  issued,
  credited,
  journal,
  outcomes,
  ops

vars == <<seq, issued, credited, journal, outcomes, ops>>

UsedKey(k) == \E idx \in 1..Len(journal): journal[idx].key = k

FirstNote(k) ==
  LET idx == CHOOSE j \in 1..Len(journal): journal[j].key = k
  IN journal[idx].note

RECURSIVE JournalSumFor(_, _)
JournalSumFor(entries, i) ==
  IF Len(entries) = 0 THEN 0
  ELSE (IF Head(entries).inv = i THEN Head(entries).amt ELSE 0)
       + JournalSumFor(Tail(entries), i)

CredSum(c) == c[1] + c[2]

Outcome(t, k, n, s1, s2, j1, j2, c1, c2) ==
  [kind |-> t, key |-> k, note |-> n, sb |-> s1, sa |-> s2,
   jb |-> j1, ja |-> j2, cb |-> c1, ca |-> c2]

Init ==
  /\ seq = 0
  /\ issued = <<>>
  /\ credited = [i \in Invoices |-> 0]
  /\ journal = <<>>
  /\ outcomes = <<>>
  /\ ops = 0

NextNumber ==
  LET c == seq
      newc == c + (IF GapNumber THEN 2 ELSE 1)
      n == IF DuplicateNumber THEN (IF c > 0 THEN c ELSE 1) ELSE newc
  IN /\ ops < MaxOps
     /\ c < MaxSeq
     /\ newc <= MaxSeq
     /\ seq' = newc
     /\ issued' = Append(issued, ImplFormat(n))
     /\ outcomes' = Append(outcomes,
                      Outcome("numbered", 0, n, c, newc,
                              Len(journal), Len(journal),
                              CredSum(credited), CredSum(credited)))
     /\ UNCHANGED <<credited, journal>>
     /\ ops' = ops + 1

ApplyCredit(k, inv, amt, noteNo) ==
  LET used == UsedKey(k)
      cb == CredSum(credited)
      newCred == [credited EXCEPT ![inv] = credited[inv] + amt]
      ca == CredSum(newCred)
      refused == amt = 0 \/ credited[inv] + amt > Cap
      jlen == Len(journal)
      record == [key |-> k, inv |-> inv, amt |-> amt, note |-> noteNo]
  IN /\ ops < MaxOps
     /\ jlen < MaxJournal
     /\ issued' = issued
     /\ IF used
        THEN IF DuplicateKeyNewNote
             THEN /\ journal' = Append(journal, record)
                  /\ credited' = newCred
                  /\ seq' = seq
                  /\ outcomes' = Append(outcomes,
                                   Outcome("replayed", k, noteNo, seq, seq,
                                           jlen, jlen + 1, cb, ca))
                  /\ ops' = ops + 1
             ELSE /\ seq' = seq
                  /\ journal' = journal
                  /\ credited' = credited
                  /\ outcomes' = Append(outcomes,
                                   Outcome("replayed", k, FirstNote(k), seq, seq,
                                           jlen, jlen, cb, cb))
                  /\ ops' = ops + 1
        ELSE IF refused
        THEN /\ journal' = journal
             /\ credited' = credited
             /\ seq' = IF FailedCreditMutates THEN seq + 1 ELSE seq
             /\ outcomes' = Append(outcomes,
                              Outcome("refused", k, noteNo, seq,
                                      IF FailedCreditMutates THEN seq + 1 ELSE seq,
                                      jlen, jlen, cb, cb))
             /\ ops' = ops + 1
        ELSE /\ journal' = Append(journal, record)
             /\ credited' = newCred
             /\ seq' = seq
             /\ outcomes' = Append(outcomes,
                              Outcome("applied", k, noteNo, seq, seq,
                                      jlen, jlen + 1, cb, ca))
             /\ ops' = ops + 1

Next ==
  \/ NextNumber
  \/ \E k \in Keys, inv \in Invoices, amt \in Amounts, n \in NoteNos :
       ApplyCredit(k, inv, amt, n)

Spec == Init /\ [][Next]_vars

TypeOk ==
  /\ seq \in 0..MaxSeq
  /\ Len(issued) <= MaxSeq
  /\ \A j \in 1..Len(issued): issued[j] \in {ImplFormat(n) : n \in 1..MaxSeq}
  /\ credited \in [Invoices -> 0..Cap]
  /\ Len(journal) <= MaxJournal
  /\ \A j \in 1..Len(journal):
       /\ journal[j].key \in Keys
       /\ journal[j].inv \in Invoices
       /\ journal[j].amt \in Amounts
       /\ journal[j].note \in NoteNos
  /\ Len(outcomes) <= MaxOps
  /\ \A j \in 1..Len(outcomes):
       /\ outcomes[j].kind \in {"applied", "replayed", "refused", "numbered"}
       /\ outcomes[j].key \in 0..2
       /\ outcomes[j].note \in 0..MaxSeq
       /\ outcomes[j].sb \in 0..MaxSeq
       /\ outcomes[j].sa \in 0..MaxSeq
       /\ outcomes[j].jb \in 0..MaxJournal
       /\ outcomes[j].ja \in 0..MaxJournal
       /\ outcomes[j].cb \in 0..MaxCred
       /\ outcomes[j].ca \in 0..MaxCred
  /\ ops \in 0..MaxOps

SequentialGapFree ==
  /\ seq = Len(issued)
  /\ \A j \in 1..Len(issued): issued[j] = OracleFormat(j)

NoDuplicates ==
  \A i, j \in 1..Len(issued): i < j => issued[i] /= issued[j]

CounterMatchesNumber ==
  /\ seq = Len(issued)
  /\ (Len(issued) > 0 => issued[Len(issued)] = ImplFormat(seq))

OracleAgreement ==
  \A n \in {0, 1, 2, 5, 6, 9, 10, 99, 100, 999, 1000, 9999, 10000,
            99999, 100000, 999999, 1000000} :
      ImplFormat(n) = OracleFormat(n)

WidthBound ==
  /\ ImplFormat(1) = "CN-000001"
  /\ ImplFormat(999999) = "CN-999999"
  /\ ImplFormat(1000000) = "CN-1000000"

NoDuplicateKeys ==
  \A i, j \in 1..Len(journal): i < j => journal[i].key /= journal[j].key

ReplayReturnsOriginal ==
  \A o \in 1..Len(outcomes):
    outcomes[o].kind = "replayed" =>
      outcomes[o].note = FirstNote(outcomes[o].key)

ReplayNoMutation ==
  \A o \in 1..Len(outcomes):
    outcomes[o].kind = "replayed" =>
      /\ outcomes[o].sb = outcomes[o].sa
      /\ outcomes[o].jb = outcomes[o].ja
      /\ outcomes[o].cb = outcomes[o].ca

FailedNoMutation ==
  \A o \in 1..Len(outcomes):
    outcomes[o].kind = "refused" =>
      /\ outcomes[o].sb = outcomes[o].sa
      /\ outcomes[o].jb = outcomes[o].ja
      /\ outcomes[o].cb = outcomes[o].ca

JournalConsistent ==
  \A i \in Invoices:
    credited[i] = JournalSumFor(journal, i)

Inv ==
  /\ TypeOk
  /\ SequentialGapFree
  /\ NoDuplicates
  /\ CounterMatchesNumber
  /\ OracleAgreement
  /\ WidthBound
  /\ NoDuplicateKeys
  /\ ReplayReturnsOriginal
  /\ ReplayNoMutation
  /\ FailedNoMutation
  /\ JournalConsistent
=============================================================================
