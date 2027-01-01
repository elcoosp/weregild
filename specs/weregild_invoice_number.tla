----------------------- MODULE weregild_invoice_number -----------------------
(*
  Protocol-level TLA+ model of weregild's invoice-book numbering (WER-22).

  Modelled from weregild/invoice.blood (InvoiceBook.next_number, from_parts):
    - each InvoiceBook carries its own counter seq, starting at 0;
    - next_number advances the book's counter by exactly one and returns
      PREFIX-000001, PREFIX-000002, ... with the decimal body zero-padded to
      six digits; a body six digits or wider is returned unpadded;
    - a book persisted with its counter (wire/store) reopens at that counter
      and continues the sequence with no gap and no repeat;
    - concurrent issuance is serialized: each issuance is an atomic
      read-increment-write of the book's counter, so two issuances claim two
      consecutive numbers;
    - a counter at its maximum (u64::MAX in the implementation, modelled at the
      finite boundary MaxSeq because TLC integers are 32-bit) refuses with
      std.Overflow; the boundary sits one past the largest issuable number.

  Finite abstraction:
    two books (prefixes INV and CR), counters bounded at MaxSeq = 6, at most
    MaxOps = 3 operations, and issued number histories per book. Each state is
    the book counters, the durable saved counters, the issued number lists and
    the operation count; the transition system explores every interleaving of
    sequential issue, concurrent two-number issue, persistence and reopen.

  Independent numbering oracle:
    OracleFormat builds the body by repeated division by ten (Digits), then
    prepends Repeat("0", 6 - Len(Digits(n))) and concatenates through a digit
    string table. It never calls the implementation's positional extraction
    (ImplBodyW, which splits a six-position body by powers of ten).
    WrongOracle shifts the oracle's number by one, showing the agreement
    invariants (SequentialGapFree, OracleAgreement) are not an identity copy.

  Main config checks:
    TypeOk              : counters, saved counters, operation count and issued
                          history lengths stay in their bounded domains
    SequentialGapFree   : per book, the j-th issued number equals the oracle
                          number for position j, and the book counter equals
                          the count issued (sequential, gap-free)
    NoDuplicates        : no number is issued twice (within or across books)
    PerBookIndependent  : each book starts at its own PREFIX-000001 and grows
                          its own counter, independent of the other book
    OracleAgreement     : implementation format equals the independent oracle
                          on the empty, one-, boundary- and seven-digit bodies
    WidthBound          : the format is zero-padded to six digits below
                          1,000,000 and widens without truncation above it
    OverflowBound       : a counter at the boundary is refused std.Overflow;
                          the counter below it formats its successor
    PersistenceOk       : the durable counter equals the live counter so a
                          reopened book continues the same sequence

  Mutants flip one flag at a time and must fail:
    SkipNumber      : the counter advances by two, skipping a number
    DuplicateNumber : a non-first issuance repeats the previous number
    WrongPadding    : the body is zero-padded to five digits instead of six
    SharedCounter   : both books draw from one shared counter
    RollbackGap     : reopen restores a stale (one lower) counter
    WrongOracle     : the oracle itself is off by one
    LostUpdate      : two concurrent issuances claim the same number
    OverflowAccepted: next_number accepts a counter at the boundary
*)
EXTENDS Naturals, Sequences, FiniteSets

CONSTANTS
  SkipNumber,
  DuplicateNumber,
  WrongPadding,
  SharedCounter,
  RollbackGap,
  WrongOracle,
  LostUpdate,
  OverflowAccepted

Books == {1, 2}
MaxSeq == 6
MaxOps == 3
OverflowAt == MaxSeq

Prefix(b) == IF b = 1 THEN "INV" ELSE "CR"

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

ImplFormat(b, n) ==
  Prefix(b) \o "-" \o ImplBodyW(n, IF WrongPadding THEN 5 ELSE 6)

(* Independent oracle: repeated division by ten, then left-pad to six. *)
OracleBody(n) ==
  LET ds == Digits(n)
  IN IF Len(ds) < 6
     THEN Repeat("0", 6 - Len(ds)) \o JoinDRec(ds)
     ELSE JoinDRec(ds)

OracleFormat(b, n) ==
  LET k == IF WrongOracle THEN n + 1 ELSE n
  IN Prefix(b) \o "-" \o OracleBody(k)

ImplNext(b, c) ==
  IF c = OverflowAt /\ ~OverflowAccepted
  THEN [ok |-> FALSE, failure |-> "Overflow", number |-> ""]
  ELSE [ok |-> TRUE, failure |-> "None", number |-> ImplFormat(b, c + 1)]

VARIABLES
  counters,
  issued,
  saved,
  ops

vars == <<counters, issued, saved, ops>>

TotalIssued == Len(issued[1]) + Len(issued[2])

Issue(b) ==
  LET c == counters[b]
      n == IF SkipNumber THEN c + 2
           ELSE IF DuplicateNumber THEN (IF c > 0 THEN c ELSE 1)
           ELSE IF SharedCounter THEN TotalIssued + 1
           ELSE c + 1
  IN /\ ops < MaxOps
     /\ n <= MaxSeq
     /\ counters' = [counters EXCEPT ![b] = n]
     /\ saved' = [saved EXCEPT ![b] = n]
     /\ issued' = [issued EXCEPT ![b] = Append(issued[b], ImplFormat(b, n))]
     /\ ops' = ops + 1

ConcurrentIssue(b) ==
  LET c == counters[b]
      n1 == c + 1
      n2 == IF LostUpdate THEN c + 1 ELSE c + 2
      cn == IF LostUpdate THEN c + 1 ELSE c + 2
  IN /\ ops < MaxOps
     /\ n2 <= MaxSeq
     /\ counters' = [counters EXCEPT ![b] = cn]
     /\ saved' = [saved EXCEPT ![b] = cn]
     /\ issued' = [issued EXCEPT ![b] =
                     Append(Append(issued[b], ImplFormat(b, n1)), ImplFormat(b, n2))]
     /\ ops' = ops + 1

Reopen(b) ==
  LET restored == saved[b] - (IF RollbackGap THEN 1 ELSE 0)
  IN /\ ops < MaxOps
     /\ counters[b] > 0
     /\ counters' = [counters EXCEPT ![b] = restored]
     /\ saved' = saved
     /\ issued' = issued
     /\ ops' = ops + 1

Init ==
  /\ counters = [b \in Books |-> 0]
  /\ issued = [b \in Books |-> <<>>]
  /\ saved = [b \in Books |-> 0]
  /\ ops = 0

Next ==
  \/ \E b \in Books : Issue(b)
  \/ \E b \in Books : ConcurrentIssue(b)
  \/ \E b \in Books : Reopen(b)

Spec == Init /\ [][Next]_vars

TypeOk ==
  /\ counters \in [Books -> 0..MaxSeq]
  /\ saved \in [Books -> 0..MaxSeq]
  /\ ops \in 0..MaxOps
  /\ \A b \in Books : Len(issued[b]) <= MaxSeq

SequentialGapFree ==
  \A b \in Books :
    /\ counters[b] = Len(issued[b])
    /\ \A j \in 1..Len(issued[b]) : issued[b][j] = OracleFormat(b, j)

NoDuplicates ==
  \A b1 \in Books :
    \A b2 \in Books :
      \A i \in 1..Len(issued[b1]) :
        \A j \in 1..Len(issued[b2]) :
          (b1 = b2 /\ i = j) \/ issued[b1][i] /= issued[b2][j]

PerBookIndependent ==
  \A b \in Books :
    /\ counters[b] = Len(issued[b])
    /\ (Len(issued[b]) > 0 => issued[b][1] = Prefix(b) \o "-000001")
    /\ \A j \in 1..Len(issued[b]) : issued[b][j] = OracleFormat(b, j)

OracleAgreement ==
  \A b \in Books :
    \A n \in {0, 1, 2, 5, 6, 9, 10, 99, 100, 999, 1000, 9999, 10000,
              99999, 100000, 999999, 1000000} :
      ImplFormat(b, n) = OracleFormat(b, n)

WidthBound ==
  /\ ImplFormat(1, 1) = "INV-000001"
  /\ ImplFormat(1, 999999) = "INV-999999"
  /\ ImplFormat(1, 1000000) = "INV-1000000"
  /\ ImplFormat(2, 1) = "CR-000001"
  /\ ImplFormat(2, 123456) = "CR-123456"

OverflowBound ==
  LET r == ImplNext(1, OverflowAt)
  IN /\ r.ok = FALSE
     /\ r.failure = "Overflow"
     /\ ImplNext(1, OverflowAt - 1).ok = TRUE
     /\ ImplNext(1, 0).number = "INV-000001"

PersistenceOk ==
  \A b \in Books : saved[b] = counters[b]

Inv ==
  /\ TypeOk
  /\ SequentialGapFree
  /\ NoDuplicates
  /\ PerBookIndependent
  /\ OracleAgreement
  /\ WidthBound
  /\ OverflowBound
  /\ PersistenceOk
=============================================================================
