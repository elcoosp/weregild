----------------------- MODULE weregild_fee -----------------------
(*
  Protocol-level TLA+ model of weregild's payment-processor fee at
  settlement (WER-38).

  Modelled from weregild/reconcile.blood (settle_with_fee):
    - a fee rate above 10000 basis points fails std.Malformed;
    - for each payment the fee is fee_bps basis points of the gross
      amount, rounded once into the currency's minor unit with the
      caller's decimal.Rounding mode;
    - the net amount is gross minus fee; when net is zero or below the
      payment fails std.Malformed;
    - the net amount is then applied with the WER-34 single-payment
      settlement rule (paid capped by the invoice gross, outstanding =
      invoice - paid, unapplied = net - paid);
    - fee_bps = 0 settles exactly like settle.

  Finite abstraction:
    18 payment amounts (-1..10000 minor units, including the 1499/10 bps
    double-rounding witness, the 250/100 bps tie and the negative/zero
    net boundary), 17 basis-point rates (0..12000), 7 decimal.Rounding
    modes and 9 invoice grosses,
    scanned by a deterministic index counter. Each reachable state is
    one payment/fee/rounding/invoice input with its computed fee, net,
    acceptance, failure and settlement outcome, plus the plain WER-34
    settle outcome for the zero-rate identity.

  Independent oracle:
    OracleFee chooses the rounded fee by scanning integer candidates
    0..floor(num/10000)+1 with multiplication comparisons (floor/ceil
    extrema) or distance comparisons with a mode-specific tie rule; it
    never calls the implementation quotient/remainder formula.
    OracleNet(gross, bps, mode) = gross - OracleFee(...).
    WrongOracle makes the oracle off by one, showing the agreement
    invariants are not an identity copy.

  Main config checks:
    TypeOk            : state domains are finite and bounded
    RateBoundOk       : fee_bps > 10000 is rejected with Malformed
    NetPositive       : an accepted outcome has net > 0
    NetBounds         : an accepted outcome has 0 <= net <= gross
    FeeBounds         : an accepted outcome has 0 <= fee <= gross
    FeeArithmetic     : an accepted outcome has gross = net + fee
    SingleRounding    : the accepted fee equals the independent
                        single-rounding oracle
    OracleAgreement   : the accepted net equals the independent oracle
    NetRefusal        : fee_bps <= 10000 and net <= 0 is rejected with
                        Malformed
    ZeroRateIdentity  : fee_bps = 0 gives fee 0, net = gross and the
                        same settlement outcome as plain settle
    SettlementBounds  : an accepted settlement keeps paid in
                        [0, min(net, invoice)] with outstanding =
                        invoice - paid and unapplied = net - paid

  Mutants flip one flag at a time and must fail:
    NegativeNetAccepted    : drops the net > 0 guard (accepts a
                             non-positive net; the rate cap keeps the
                             reachable boundary at net = 0)
    OverBpsAccepted        : accepts a rate above 10000 bps and passes
                             the payment through unfee'd
    DoubleRounding         : rounds the fee twice (hundredths, then
                             minor units) instead of once
    ZeroRateIdentityBroken : charges one minor unit at fee_bps = 0
    FeeAddedToNet          : net = gross + fee instead of gross - fee
    WrongOracle            : the oracle is off by one (non-identity)
    OverSettle             : settles without the invoice gross cap
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  NegativeNetAccepted,
  OverBpsAccepted,
  DoubleRounding,
  ZeroRateIdentityBroken,
  FeeAddedToNet,
  WrongOracle,
  OverSettle

Grosses ==
  <<-1, 0, 1, 2, 3, 5, 7, 10, 25, 50, 100, 150, 250, 999, 1000, 1499, 2500, 10000>>

Bps ==
  <<0, 1, 10, 50, 100, 250, 290, 500, 999, 1000, 2500, 5000, 9900, 9999, 10000, 10001, 12000>>

Modes ==
  <<"HalfEven", "HalfAwayFromZero", "HalfTowardZero",
    "TowardZero", "AwayFromZero", "Ceiling", "Floor">>

Invoices == <<1, 2, 5, 10, 25, 100, 250, 1000, 10000>>

NG == Len(Grosses)
NB == Len(Bps)
NM == Len(Modes)
NI == Len(Invoices)
Total == NG * NB * NM * NI

InputAt(i) ==
  LET im == i % NM
      ib == (i \div NM) % NB
      ig == (i \div (NM * NB)) % NG
      ii == i \div (NM * NB * NG)
  IN [gross |-> Grosses[ig + 1],
      bps |-> Bps[ib + 1],
      mode |-> Modes[im + 1],
      invoice |-> Invoices[ii + 1]]

(* Implementation rounding over non-negative num and positive den. *)
ImplRound(num, den, mode) ==
  LET q == num \div den
      r == num % den
  IN CASE mode = "Floor" -> q
        [] mode = "Ceiling" -> IF r = 0 THEN q ELSE q + 1
        [] mode = "TowardZero" -> q
        [] mode = "AwayFromZero" -> IF r = 0 THEN q ELSE q + 1
        [] mode = "HalfEven" ->
             IF 2 * r > den THEN q + 1
             ELSE IF 2 * r < den THEN q
             ELSE IF q % 2 = 0 THEN q ELSE q + 1
        [] mode = "HalfAwayFromZero" ->
             IF 2 * r >= den THEN q + 1 ELSE q
        [] mode = "HalfTowardZero" ->
             IF 2 * r > den THEN q + 1 ELSE q

ImplFee(gross, bps, mode) ==
  IF bps = 0 /\ ZeroRateIdentityBroken
  THEN 1
  ELSE LET once == ImplRound(gross * bps, 10000, mode)
           twice == ImplRound(ImplRound(gross * bps, 100, mode), 100, mode)
       IN IF DoubleRounding THEN twice ELSE once

(* Independent oracle: candidate scan by multiplication and distance. *)
OracleQs(num) ==
  LET q == num \div 10000
  IN q..(q + 1)

OracleDist(num, k) ==
  IF num >= k * 10000 THEN num - k * 10000 ELSE k * 10000 - num

OracleTie(mode, k, m) ==
  IF mode = "HalfEven"
  THEN ((k % 2 = 0 /\ m % 2 /= 0) \/ k = m)
  ELSE IF mode = "HalfAwayFromZero" THEN k >= m
  ELSE k <= m

OracleAdmissible(num, mode, k) ==
  LET qs == OracleQs(num)
  IN IF mode \in {"Floor", "TowardZero"}
     THEN /\ k * 10000 <= num
          /\ \A m \in qs : (m * 10000 <= num) => k >= m
     ELSE IF mode \in {"Ceiling", "AwayFromZero"}
     THEN /\ k * 10000 >= num
          /\ \A m \in qs : (m * 10000 >= num) => k <= m
     ELSE /\ \A m \in qs :
             OracleDist(num, k) < OracleDist(num, m)
             \/ (OracleDist(num, k) = OracleDist(num, m)
                 /\ OracleTie(mode, k, m))

OracleFee(gross, bps, mode) ==
  LET num == gross * bps
      qs == OracleQs(num)
      best == CHOOSE k \in qs : OracleAdmissible(num, mode, k)
  IN IF WrongOracle THEN best + 1 ELSE best

OracleNet(gross, bps, mode) == gross - OracleFee(gross, bps, mode)

ImplSettle(amount, invoice) ==
  LET p == IF OverSettle
           THEN amount
           ELSE IF amount < invoice THEN amount ELSE invoice
  IN [paid |-> p, outstanding |-> invoice - p, unapplied |-> amount - p]

PlainOutcome(gross, invoice) ==
  IF gross <= 0
  THEN [ok |-> FALSE, failure |-> "Malformed",
        paid |-> 0, outstanding |-> invoice, unapplied |-> 0]
  ELSE LET p == IF gross < invoice THEN gross ELSE invoice
       IN [ok |-> TRUE, failure |-> "None",
           paid |-> p, outstanding |-> invoice - p, unapplied |-> gross - p]

ImplOutcome(gross, bps, mode, invoice) ==
  IF bps > 10000 /\ ~OverBpsAccepted
  THEN LET f == ImplFee(gross, bps, mode)
       IN [ok |-> FALSE, failure |-> "Malformed", fee |-> f,
           net |-> gross - f, paid |-> 0, outstanding |-> invoice,
           unapplied |-> 0]
  ELSE LET f == IF bps > 10000 THEN 0 ELSE ImplFee(gross, bps, mode)
           n == IF bps > 10000 THEN gross
                ELSE IF FeeAddedToNet THEN gross + f
                ELSE gross - f
           rejected == n <= 0 /\ ~NegativeNetAccepted
       IN IF rejected
          THEN [ok |-> FALSE, failure |-> "Malformed", fee |-> f,
                net |-> n, paid |-> 0, outstanding |-> invoice,
                unapplied |-> 0]
          ELSE LET s == ImplSettle(n, invoice)
               IN [ok |-> TRUE, failure |-> "None", fee |-> f,
                   net |-> n, paid |-> s.paid,
                   outstanding |-> s.outstanding,
                   unapplied |-> s.unapplied]

VARIABLES
  idx,
  gross,
  bps,
  mode,
  invoice,
  fee,
  net,
  ok,
  failure,
  paid,
  outstanding,
  unapplied,
  plainOk,
  plainFailure,
  plainPaid,
  plainOutstanding,
  plainUnapplied

vars == <<idx, gross, bps, mode, invoice, fee, net, ok, failure,
          paid, outstanding, unapplied,
          plainOk, plainFailure, plainPaid, plainOutstanding, plainUnapplied>>

TypeOk ==
  /\ idx \in 0..(Total - 1)
  /\ gross \in {Grosses[i] : i \in 1..NG}
  /\ bps \in {Bps[i] : i \in 1..NB}
  /\ mode \in {Modes[i] : i \in 1..NM}
  /\ invoice \in {Invoices[i] : i \in 1..NI}
  /\ ok \in BOOLEAN
  /\ failure \in {"None", "Malformed"}
  /\ fee \in -100000..100000
  /\ net \in -100000..100000
  /\ paid \in -100000..100000
  /\ outstanding \in -100000..100000
  /\ unapplied \in -100000..100000
  /\ plainOk \in BOOLEAN
  /\ plainFailure \in {"None", "Malformed"}
  /\ plainPaid \in -100000..100000
  /\ plainOutstanding \in -100000..100000
  /\ plainUnapplied \in -100000..100000

Init ==
  LET inp == InputAt(0)
      r == ImplOutcome(inp.gross, inp.bps, inp.mode, inp.invoice)
      p == PlainOutcome(inp.gross, inp.invoice)
  IN /\ idx = 0
     /\ gross = inp.gross
     /\ bps = inp.bps
     /\ mode = inp.mode
     /\ invoice = inp.invoice
     /\ fee = r.fee
     /\ net = r.net
     /\ ok = r.ok
     /\ failure = r.failure
     /\ paid = r.paid
     /\ outstanding = r.outstanding
     /\ unapplied = r.unapplied
     /\ plainOk = p.ok
     /\ plainFailure = p.failure
     /\ plainPaid = p.paid
     /\ plainOutstanding = p.outstanding
     /\ plainUnapplied = p.unapplied

Next ==
  LET nxt == (idx + 1) % Total
      inp == InputAt(nxt)
      r == ImplOutcome(inp.gross, inp.bps, inp.mode, inp.invoice)
      p == PlainOutcome(inp.gross, inp.invoice)
  IN /\ idx' = nxt
     /\ gross' = inp.gross
     /\ bps' = inp.bps
     /\ mode' = inp.mode
     /\ invoice' = inp.invoice
     /\ fee' = r.fee
     /\ net' = r.net
     /\ ok' = r.ok
     /\ failure' = r.failure
     /\ paid' = r.paid
     /\ outstanding' = r.outstanding
     /\ unapplied' = r.unapplied
     /\ plainOk' = p.ok
     /\ plainFailure' = p.failure
     /\ plainPaid' = p.paid
     /\ plainOutstanding' = p.outstanding
     /\ plainUnapplied' = p.unapplied

Spec == Init /\ [][Next]_vars

RateBoundOk == bps > 10000 => (~ok /\ failure = "Malformed")

NetPositive == ok => net > 0

NetBounds == ok => (0 <= net /\ net <= gross)

FeeBounds == ok => (0 <= fee /\ fee <= gross)

FeeArithmetic == ok => gross = net + fee

SingleRounding == (ok /\ bps <= 10000) => fee = OracleFee(gross, bps, mode)

OracleAgreement == (ok /\ bps <= 10000) => net = OracleNet(gross, bps, mode)

NetRefusal == (bps <= 10000 /\ net <= 0) => (~ok /\ failure = "Malformed")

ZeroRateIdentity ==
  bps = 0 =>
    /\ fee = 0
    /\ net = gross
    /\ ok = plainOk
    /\ failure = plainFailure
    /\ paid = plainPaid
    /\ outstanding = plainOutstanding
    /\ unapplied = plainUnapplied

SettlementBounds ==
  ok =>
    /\ paid >= 0
    /\ paid <= invoice
    /\ paid <= net
    /\ outstanding >= 0
    /\ unapplied >= 0
    /\ outstanding = invoice - paid
    /\ unapplied = net - paid

Inv ==
  /\ TypeOk
  /\ RateBoundOk
  /\ NetPositive
  /\ NetBounds
  /\ FeeBounds
  /\ FeeArithmetic
  /\ SingleRounding
  /\ OracleAgreement
  /\ NetRefusal
  /\ ZeroRateIdentity
  /\ SettlementBounds
=============================================================================
