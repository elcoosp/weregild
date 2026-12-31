----------------------- MODULE weregild_credit_ledger -----------------------
(*
  Protocol-level TLA+ model of weregild's credit ledger bookkeeping (WER-29/30).

  Modelled from weregild/credit.blood:
    CreditLedger.apply key lookup -> replay recorded note with no state change
    otherwise apply a positive note only if cumulative credited <= gross cap
    and record one journal entry; a refused credit records nothing.

  Finite abstraction:
    two invoices with true gross caps 4 and 3 minor units, two idempotency
    keys, credit amounts 1..4, and a journal bounded to three entries. The
    credit for an invoice is its journal sum. Ledger state is (credited, journal).

  Main config checks:
    Bound            : credited[invoice] <= true gross for every invoice
    JournalConsistent: credited[invoice] = sum of journal amounts for that invoice
    NoDuplicateKeys  : an idempotency key appears at most once in the journal
  Mutants remove one rule at a time and must fail:
    AllowOverCredit    : skip the cumulative gross bound
    AllowDuplicateKey  : append a repeated key instead of replaying
    CorrectCreditSum   : update credited by adding the new amount
*)
EXTENDS Naturals, Sequences, FiniteSets

CONSTANTS
  AllowOverCredit,
  AllowDuplicateKey,
  CorrectCreditSum

Invoices == {1, 2}
Keys == {1, 2}
Amounts == 1..4
MaxJournal == 3

TrueGross(i) ==
  IF i = 1 THEN 4 ELSE 3

Entries == { [key |-> k, inv |-> i, amt |-> a] : k \in Keys, i \in Invoices, a \in Amounts }

VARIABLES
  credited,
  journal

vars == <<credited, journal>>

TypeOk ==
  /\ credited \in [Invoices -> 0..20]
  /\ journal \in Seq(Entries)
  /\ Len(journal) <= MaxJournal

Init ==
  /\ credited = [i \in Invoices |-> 0]
  /\ journal = <<>>

UsedKey(k) ==
  \E idx \in 1..Len(journal): journal[idx].key = k

RECURSIVE SumFor(_, _)
SumFor(seq, i) ==
  IF Len(seq) = 0 THEN 0
  ELSE (IF Head(seq).inv = i THEN Head(seq).amt ELSE 0) + SumFor(Tail(seq), i)

Apply(k, inv, amt) ==
  LET used == UsedKey(k)
      next == credited[inv] + amt
      over == next > TrueGross(inv)
  IN IF used
     THEN IF AllowDuplicateKey /\ Len(journal) < MaxJournal
          THEN /\ journal' = Append(journal, [key |-> k, inv |-> inv, amt |-> amt])
               /\ credited' = [credited EXCEPT ![inv] =
                    IF CorrectCreditSum THEN next ELSE amt]
          ELSE UNCHANGED vars
     ELSE IF (~over \/ AllowOverCredit) /\ Len(journal) < MaxJournal
          THEN /\ journal' = Append(journal, [key |-> k, inv |-> inv, amt |-> amt])
               /\ credited' = [credited EXCEPT ![inv] =
                    IF CorrectCreditSum THEN next ELSE amt]
          ELSE UNCHANGED vars

Next ==
  \E k \in Keys, inv \in Invoices, amt \in Amounts: Apply(k, inv, amt)

Spec ==
  Init /\ [][Next]_vars

Bound ==
  \A i \in Invoices: credited[i] <= TrueGross(i)

JournalConsistent ==
  \A i \in Invoices: credited[i] = SumFor(journal, i)

NoDuplicateKeys ==
  \A x, y \in 1..Len(journal): x < y => journal[x].key # journal[y].key

Inv ==
  /\ TypeOk
  /\ Bound
  /\ JournalConsistent
  /\ NoDuplicateKeys
=============================================================================
