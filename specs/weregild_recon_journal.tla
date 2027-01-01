----------------------- MODULE weregild_recon_journal -----------------------
(*
  Protocol-level TLA+ model of weregild reconciliation journal persistence and
  resume (WER-35).

  Modelled from weregild/reconcile.blood (resume, settle_core) and
  weregild.store/store.blood (save_reconciliation, load_reconciliation):

    - a Reconciliation carries one Settlement per Issued invoice in input
      order: [number, gross, paid, outstanding], plus an unapplied total;
    - save validates every settlement (non-empty unique number, gross >= 0,
      0 <= paid <= gross, outstanding = gross - paid) and the unapplied total,
      and the store writes the journal as CUR / UNAPPLIED / COUNT / SETTLE
      rows;
    - load reads the stored document back and refuses a document that has no
      @recon section, a foreign currency code, a count that disagrees with the
      SETTLE rows, a settlement whose paid amount is outside 0..=gross, an
      outstanding amount that is not gross - paid, or a duplicate settlement
      row;
    - resume validates the prior journal the same way and rejects a prior
      naming an absent invoice, a prior gross that differs from the invoice
      gross, a duplicate row, or a paid amount outside 0..=gross; it then
      seeds each invoice's already-paid amount before applying a new positive
      payment with the WER-34 reference-first cascade rules, starting
      unapplied at zero.

  Finite abstraction:
    two invoices "A" (gross 4) and "B" (gross 7); prior paid amounts for A in
    {0, 2, 4, -1, 5} and B in {0, 3, 7, -1, 8} (the negative and above-gross
    values are tampered priors); unapplied totals {0, 2}; payment references
    {"A", "B", "Z" (absent)}; payment amounts {-1, 0, 1, 3, 5}; six document
    tamper kinds plus none (paid-over-gross, outstanding-mismatch,
    count-mismatch, foreign-currency, duplicate-row, missing-section); and
    four prior kinds (none, absent invitation, gross-mismatch, duplicate).
    A deterministic index scans every scenario.

  Independent oracle (never calls the implementation predicates):
    ORowPaid folds the prior settlement rows, OracleResume computes the seeded
    capacities and the reference-first allocation by direct arithmetic, and
    OracleLoad re-derives the accepted document conditions with set
    quantifiers. OracleAgreement compares the implementation outputs with the
    oracle, and the WrongOracle mutant shows the oracle is not an identity
    copy.

  Main config checks:
    TypeOk                  : state domains and bounds
    RoundtripExact          : a valid saved journal reloads with the exact same
                              number, gross, paid, outstanding and unapplied
    TamperedRejected        : every tampered or foreign document is refused
    LoadedRowsBound         : every accepted loaded row has 0 <= paid <= gross
                              and outstanding = gross - paid
    LoadOracleAgreement     : load acceptance agrees with the oracle
    TamperedPriorRejected   : resume acceptance agrees with the independent
                              prior-validity oracle (every inconsistent prior
                              is refused)
    ResumeSeedsPaid         : a resumable journal keeps the prior paid amount
                              before applying the new payment
    ResumePaidBounds        : 0 <= resumed paid <= gross on every invoice
    ResumeConservation      : resumed outstanding = gross - paid
    ResumeOracleAgreement   : resumed paid, outstanding and unapplied equal
                              the independent oracle
    FailedResumeNoState     : a refused resume emits no settlement state
    Inv                     : conjunction of the above

  Mutants flip one flag at a time and must fail:
    TamperedPaidAccepted         : load accepts paid above gross
    DuplicateAccepted            : load accepts duplicate settlement rows
    CountMismatchAccepted        : load accepts a count disagreeing with rows
    OutstandingMismatchAccepted  : load accepts outstanding /= gross - paid
    DuplicatePriorAccepted       : resume accepts a duplicate prior row
    ResumeOverwritesPaid         : resume ignores the prior paid seed
    RoundtripMismatch            : load corrupts the reloaded unapplied total
    WrongOracle                  : the independent oracle is off by one
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  TamperedPaidAccepted,
  DuplicateAccepted,
  CountMismatchAccepted,
  OutstandingMismatchAccepted,
  DuplicatePriorAccepted,
  ResumeOverwritesPaid,
  RoundtripMismatch,
  WrongOracle

InvoiceNumbers == {"A", "B"}
GrossOf(n) == IF n = "A" THEN 4 ELSE 7

PaidAs == <<0, 2, 4, -1, 5>>
PaidBs == <<0, 3, 7, -1, 8>>
Unapplieds == <<0, 2>>
Refs == <<"A", "B", "Z">>
Amounts == <<-1, 0, 1, 3, 5>>
Kinds == <<"none", "paid-over-gross", "outstanding-mismatch",
           "count-mismatch", "foreign-currency", "duplicate-row",
           "missing-section">>
PriorKinds == <<"none", "absent", "gross-mismatch", "duplicate">>

NA == Len(PaidAs)
NB == Len(PaidBs)
NU == Len(Unapplieds)
NR == Len(Refs)
NM == Len(Amounts)
NK == Len(Kinds)
NP == Len(PriorKinds)
TotalStates == NA * NB * NU * NR * NM * NK * NP

InputAt(i) ==
  LET ia == i % NA
      ib == (i \div NA) % NB
      iu == (i \div (NA * NB)) % NU
      ir == (i \div (NA * NB * NU)) % NR
      im == (i \div (NA * NB * NU * NR)) % NM
      ik == (i \div (NA * NB * NU * NR * NM)) % NK
      ip == i \div (NA * NB * NU * NR * NM * NK)
  IN [ paidA |-> PaidAs[ia + 1],
       paidB |-> PaidBs[ib + 1],
       unapplied |-> Unapplieds[iu + 1],
       ref |-> Refs[ir + 1],
       amount |-> Amounts[im + 1],
       kind |-> Kinds[ik + 1],
       priorKind |-> PriorKinds[ip + 1] ]

Min(x, y) == IF x < y THEN x ELSE y

(* ---------------- saved reconciliation and stored document ---------------- *)

RawRows(inp) ==
  << [number |-> "A", gross |-> 4, paid |-> inp.paidA,
      outstanding |-> 4 - inp.paidA],
     [number |-> "B", gross |-> 7, paid |-> inp.paidB,
      outstanding |-> 7 - inp.paidB] >>

ImplSaveOk(inp) ==
  /\ 0 <= inp.paidA /\ inp.paidA <= 4
  /\ 0 <= inp.paidB /\ inp.paidB <= 7
  /\ inp.unapplied >= 0

TamperedRows(inp) ==
  CASE inp.kind = "paid-over-gross" ->
         << [number |-> "A", gross |-> 4, paid |-> 5, outstanding |-> -1],
            RawRows(inp)[2] >>
    [] inp.kind = "outstanding-mismatch" ->
         << [number |-> "A", gross |-> 4, paid |-> inp.paidA,
             outstanding |-> (4 - inp.paidA) + 1],
            RawRows(inp)[2] >>
    [] inp.kind = "duplicate-row" ->
         << RawRows(inp)[1], RawRows(inp)[1], RawRows(inp)[2] >>
    [] OTHER -> RawRows(inp)

Doc(inp) ==
  [ hasRecon |-> inp.kind /= "missing-section",
    cur |-> IF inp.kind = "foreign-currency" THEN "USD" ELSE "EUR",
    unapplied |-> inp.unapplied,
    count |-> IF inp.kind = "count-mismatch" \/ inp.kind = "duplicate-row"
              THEN 3 ELSE 2,
    rows |-> TamperedRows(inp) ]

RowValid(r) ==
  /\ r.number /= ""
  /\ r.gross >= 0
  /\ r.paid >= 0
  /\ (TamperedPaidAccepted \/ r.paid <= r.gross)
  /\ (OutstandingMismatchAccepted \/ r.outstanding = r.gross - r.paid)

UniqueRows(rows) ==
  \A i \in 1..Len(rows) : \A j \in 1..Len(rows) :
    (i /= j) => rows[i].number /= rows[j].number

ImplLoadOk(doc) ==
  /\ doc.hasRecon
  /\ doc.cur = "EUR"
  /\ doc.unapplied >= 0
  /\ (CountMismatchAccepted \/ doc.count = Len(doc.rows))
  /\ \A i \in 1..Len(doc.rows) : RowValid(doc.rows[i])
  /\ (DuplicateAccepted \/ UniqueRows(doc.rows))

LoadedUnapplied(inp) ==
  inp.unapplied + (IF RoundtripMismatch THEN 1 ELSE 0)

LoadedRow(inp, k) == Doc(inp).rows[k]

(* ---------------- independent document oracle ---------------- *)

OracleLoad(doc) ==
  /\ doc.hasRecon
  /\ doc.cur = "EUR"
  /\ doc.unapplied >= 0
  /\ doc.count = Len(doc.rows)
  /\ \A r \in {doc.rows[i] : i \in 1..Len(doc.rows)} :
       /\ r.number /= ""
       /\ r.gross >= 0
       /\ r.paid >= 0
       /\ r.paid <= r.gross
       /\ r.outstanding = r.gross - r.paid
  /\ \A i, j \in 1..Len(doc.rows) :
       (i /= j) => doc.rows[i].number /= doc.rows[j].number

(* ---------------- prior journal for resume ---------------- *)

PriorRows(inp) ==
  CASE inp.priorKind = "absent" ->
         Append(RawRows(inp),
                [number |-> "Z", gross |-> 1, paid |-> 0, outstanding |-> 1])
    [] inp.priorKind = "gross-mismatch" ->
         << [number |-> "A", gross |-> 5, paid |-> inp.paidA,
             outstanding |-> 5 - inp.paidA],
            RawRows(inp)[2] >>
    [] inp.priorKind = "duplicate" ->
         << RawRows(inp)[1], RawRows(inp)[1], RawRows(inp)[2] >>
    [] OTHER -> RawRows(inp)

PriorPaidFor(inp, n) ==
  LET rows == PriorRows(inp)
      k == CHOOSE i \in 1..Len(rows) : rows[i].number = n
  IN IF \E i \in 1..Len(rows) : rows[i].number = n
     THEN rows[k].paid
     ELSE 0

ResumeValid(inp) ==
  LET rows == PriorRows(inp)
  IN /\ inp.amount > 0
     /\ \A i \in 1..Len(rows) :
          /\ rows[i].number \in InvoiceNumbers
          /\ rows[i].gross = GrossOf(rows[i].number)
          /\ 0 <= rows[i].paid /\ rows[i].paid <= rows[i].gross
     /\ (DuplicatePriorAccepted \/ UniqueRows(rows))

(* Independent prior-validity oracle: set-quantified over the prior rows and
   separate from ResumeValid so a validation regression cannot be masked. *)
PriorOracle(inp) ==
  LET rows == PriorRows(inp)
  IN /\ inp.amount > 0
     /\ \A r \in {rows[i] : i \in 1..Len(rows)} :
          /\ r.number \in InvoiceNumbers
          /\ r.gross = GrossOf(r.number)
          /\ 0 <= r.paid /\ r.paid <= r.gross
     /\ \A i, j \in 1..Len(rows) :
          (i /= j) => rows[i].number /= rows[j].number

ImplSeed(inp, n) ==
  IF ResumeOverwritesPaid THEN 0 ELSE PriorPaidFor(inp, n)

RefStep(seedA, seedB, ref, amt) ==
  IF ref = "A"
  THEN LET k == Min(amt, 4 - seedA)
       IN [ a |-> seedA + k, b |-> seedB, rem |-> amt - k ]
  ELSE IF ref = "B"
  THEN LET k == Min(amt, 7 - seedB)
       IN [ a |-> seedA, b |-> seedB + k, rem |-> amt - k ]
  ELSE [ a |-> seedA, b |-> seedB, rem |-> amt ]

Cascade(r) ==
  LET kA == Min(r.rem, 4 - r.a)
      ra == r.rem - kA
      kB == Min(ra, 7 - r.b)
  IN [ a |-> r.a + kA, b |-> r.b + kB, rem |-> ra - kB ]

ImplResumeResult(inp) ==
  LET s == RefStep(ImplSeed(inp, "A"), ImplSeed(inp, "B"), inp.ref, inp.amount)
      c == Cascade(s)
      ok == ResumeValid(inp)
  IN [ ok |-> ok,
       a |-> IF ok THEN c.a ELSE 0,
       b |-> IF ok THEN c.b ELSE 0,
       outA |-> IF ok THEN 4 - c.a ELSE 0,
       outB |-> IF ok THEN 7 - c.b ELSE 0,
       unapplied |-> IF ok THEN c.rem ELSE 0 ]

(* ---------------- independent resume oracle ---------------- *)

RECURSIVE ORowPaid(_, _, _)
ORowPaid(rows, n, k) ==
  IF k > Len(rows) THEN 0
  ELSE IF rows[k].number = n THEN rows[k].paid
  ELSE ORowPaid(rows, n, k + 1)

OracleResume(inp) ==
  LET sA == ORowPaid(PriorRows(inp), "A", 1)
      sB == ORowPaid(PriorRows(inp), "B", 1)
      capA == 4 - sA
      capB == 7 - sB
      refA == IF inp.ref = "A" THEN Min(inp.amount, capA) ELSE 0
      refB == IF inp.ref = "B" THEN Min(inp.amount, capB) ELSE 0
      rem1 == inp.amount - refA - refB
      cascA == Min(rem1, capA - refA)
      rem2 == rem1 - cascA
      cascB == Min(rem2, capB - refB)
      rem3 == rem2 - cascB
  IN [ a |-> sA + refA + cascA + (IF WrongOracle THEN 1 ELSE 0),
       b |-> sB + refB + cascB,
       unapplied |-> rem3 ]

VARIABLES
  idx,
  paidA,
  paidB,
  unapplied,
  ref,
  amount,
  kind,
  priorKind,
  savedOk,
  loadOk,
  loadedUnapplied,
  resumedOk,
  resumedPaidA,
  resumedPaidB,
  resumedOutstandingA,
  resumedOutstandingB,
  resumedUnapplied

vars == <<idx, paidA, paidB, unapplied, ref, amount, kind, priorKind,
          savedOk, loadOk, loadedUnapplied, resumedOk, resumedPaidA,
          resumedPaidB, resumedOutstandingA, resumedOutstandingB,
          resumedUnapplied>>

Inp == InputAt(idx)

TypeOk ==
  /\ idx \in 0..(TotalStates - 1)
  /\ paidA \in {PaidAs[i] : i \in 1..NA}
  /\ paidB \in {PaidBs[i] : i \in 1..NB}
  /\ unapplied \in {Unapplieds[i] : i \in 1..NU}
  /\ ref \in {Refs[i] : i \in 1..NR}
  /\ amount \in {Amounts[i] : i \in 1..NM}
  /\ kind \in {Kinds[i] : i \in 1..NK}
  /\ priorKind \in {PriorKinds[i] : i \in 1..NP}
  /\ savedOk \in BOOLEAN
  /\ loadOk \in BOOLEAN
  /\ loadedUnapplied \in -1..3
  /\ resumedOk \in BOOLEAN
  /\ resumedPaidA \in 0..7
  /\ resumedPaidB \in 0..7
  /\ resumedOutstandingA \in 0..4
  /\ resumedOutstandingB \in 0..7
  /\ resumedUnapplied \in 0..5

Init ==
  LET inp == InputAt(0)
      res == ImplResumeResult(inp)
      lok == ImplLoadOk(Doc(inp))
  IN /\ idx = 0
     /\ paidA = inp.paidA
     /\ paidB = inp.paidB
     /\ unapplied = inp.unapplied
     /\ ref = inp.ref
     /\ amount = inp.amount
     /\ kind = inp.kind
     /\ priorKind = inp.priorKind
     /\ savedOk = ImplSaveOk(inp)
     /\ loadOk = lok
     /\ loadedUnapplied = IF lok THEN LoadedUnapplied(inp) ELSE 0
     /\ resumedOk = res.ok
     /\ resumedPaidA = res.a
     /\ resumedPaidB = res.b
     /\ resumedOutstandingA = res.outA
     /\ resumedOutstandingB = res.outB
     /\ resumedUnapplied = res.unapplied

Next ==
  LET nxt == (idx + 1) % TotalStates
      inp == InputAt(nxt)
      res == ImplResumeResult(inp)
      lok == ImplLoadOk(Doc(inp))
  IN /\ idx' = nxt
     /\ paidA' = inp.paidA
     /\ paidB' = inp.paidB
     /\ unapplied' = inp.unapplied
     /\ ref' = inp.ref
     /\ amount' = inp.amount
     /\ kind' = inp.kind
     /\ priorKind' = inp.priorKind
     /\ savedOk' = ImplSaveOk(inp)
     /\ loadOk' = lok
     /\ loadedUnapplied' = IF lok THEN LoadedUnapplied(inp) ELSE 0
     /\ resumedOk' = res.ok
     /\ resumedPaidA' = res.a
     /\ resumedPaidB' = res.b
     /\ resumedOutstandingA' = res.outA
     /\ resumedOutstandingB' = res.outB
     /\ resumedUnapplied' = res.unapplied

Spec == Init /\ [][Next]_vars

RoundtripExact ==
  (kind = "none" /\ savedOk) =>
    /\ loadOk
    /\ loadedUnapplied = unapplied
    /\ \A i \in 1..2 :
         /\ LoadedRow(Inp, i).number = RawRows(Inp)[i].number
         /\ LoadedRow(Inp, i).gross = RawRows(Inp)[i].gross
         /\ LoadedRow(Inp, i).paid = RawRows(Inp)[i].paid
         /\ LoadedRow(Inp, i).outstanding = RawRows(Inp)[i].outstanding

TamperedRejected ==
  kind /= "none" => ~loadOk

LoadedRowsBound ==
  loadOk =>
    \A i \in 1..Len(Doc(Inp).rows) :
      /\ 0 <= Doc(Inp).rows[i].paid
      /\ Doc(Inp).rows[i].paid <= Doc(Inp).rows[i].gross
      /\ Doc(Inp).rows[i].outstanding
         = Doc(Inp).rows[i].gross - Doc(Inp).rows[i].paid

LoadOracleAgreement ==
  loadOk = OracleLoad(Doc(Inp))

TamperedPriorRejected ==
  resumedOk = PriorOracle(Inp)

ResumeSeedsPaid ==
  resumedOk =>
    /\ resumedPaidA >= PriorPaidFor(Inp, "A")
    /\ resumedPaidB >= PriorPaidFor(Inp, "B")

ResumePaidBounds ==
  resumedOk =>
    /\ 0 <= resumedPaidA /\ resumedPaidA <= 4
    /\ 0 <= resumedPaidB /\ resumedPaidB <= 7

ResumeConservation ==
  resumedOk =>
    /\ resumedOutstandingA = 4 - resumedPaidA
    /\ resumedOutstandingB = 7 - resumedPaidB
    /\ 0 <= resumedOutstandingA /\ resumedOutstandingA <= 4
    /\ 0 <= resumedOutstandingB /\ resumedOutstandingB <= 7

ResumeOracleAgreement ==
  resumedOk =>
    /\ resumedPaidA = OracleResume(Inp).a
    /\ resumedPaidB = OracleResume(Inp).b
    /\ resumedOutstandingA = 4 - OracleResume(Inp).a
    /\ resumedOutstandingB = 7 - OracleResume(Inp).b
    /\ resumedUnapplied = OracleResume(Inp).unapplied

FailedResumeNoState ==
  ~resumedOk =>
    /\ resumedPaidA = 0 /\ resumedPaidB = 0
    /\ resumedOutstandingA = 0 /\ resumedOutstandingB = 0
    /\ resumedUnapplied = 0

Inv ==
  /\ TypeOk
  /\ RoundtripExact
  /\ TamperedRejected
  /\ LoadedRowsBound
  /\ LoadOracleAgreement
  /\ TamperedPriorRejected
  /\ ResumeSeedsPaid
  /\ ResumePaidBounds
  /\ ResumeConservation
  /\ ResumeOracleAgreement
  /\ FailedResumeNoState
=============================================================================
