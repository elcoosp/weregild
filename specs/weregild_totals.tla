----------------------- MODULE weregild_totals -----------------------
(*
  Protocol-level TLA+ model of weregild's invoice totals conservation
  contract (WER-01).

  Modelled from weregild/invoice.blood:

    - LineItem.net  = round_half_even(unit_price * quantity) into minor
      units, one direct rounding;
    - line tax      = round_half_even(net * vat_bps / 10000) into minor
      units, one direct rounding from the already rounded line net;
    - line gross    = net + tax exactly;
    - Invoice.totals sums the per-line nets and per-line taxes in exact
      minor units, so subtotal = sum(line net), tax = sum(line tax),
      total = sum(line gross) = subtotal + tax with no rounding or drift
      loss at the invoice level.

  All amounts are integers in the currency's minor unit, exactly as the
  implementation stores them; the currency scale cancels out of the sum.

  Finite abstraction:
    an invoice is a sequence of 0..MaxLines lines drawn from a small grid
    LineSpecs that covers: an empty invoice, a zero line, exact and
    non-exact VAT rates, the net double-rounding witness 1.4999 (1 once,
    2 twice), the tax double-rounding witness 1.4997 (1 once, 2 twice),
    exact half-even ties on both net (2.5, 0.5) and tax (1.5, 2.5), a
    negative line, and large/fractional quantities. Every reachable
    invoice is scanned once by a deterministic index.

  Independent oracle (never calls the implementation predicates):
    OracleRound scans the two integer magnitude candidates around
    floor(|num|/den) and selects one by multiplication bound checks
    (Floor/Ceiling) or distance comparisons with an explicit tie rule
    (HalfEven). OracleTotals re-derives the per-line nets, taxes and
    grosses and the three invoice totals from the oracle alone.
    WrongOracle perturbs the oracle by one, proving the agreement
    invariants are not an identity copy.

  Main config checks:
    TypeOk                     : state domains are finite and bounded
    SubtotalIsSumNet           : subtotal = sum(line net)
    TaxTotalIsSumTax           : tax = sum(line tax)
    TotalIsSumGross            : total = sum(line gross)
    TotalEqualsSubtotalPlusTax : total = subtotal + tax
    GrossIsNetPlusTax          : every line gross = line net + line tax
    ExactMinorTotal            : sum(line gross) = sum(line net) +
                                 sum(line tax) in exact integer minor units
    NoDriftLoss                : total = sum(line net) + sum(line tax)
    LineNetSingleRounding      : every line net is one direct half-even
                                 rounding of price * quantity
    LineTaxSingleRounding      : every line tax is one direct half-even
                                 rounding of net * vat_bps / 10000
    OracleAgreement            : subtotal, tax and total equal the
                                 independent oracle totals
    DeterministicRun           : replaying the invoice reproduces the
                                 stored nets, taxes, grosses and totals

  Mutants flip one flag at a time and must fail:
    DoubleRounding  : per-line net/tax rounded twice through a finer
                      intermediate scale
    TotalDropsTax   : total is subtotal, dropping the tax sum
    SubtotalOffByOne: subtotal sum is one minor unit too high
    TaxFloor        : line tax truncates (Floor) instead of HalfEven
    LineNetCeil     : line net rounds up (Ceiling) instead of HalfEven
    TaxFromExactNet : line tax is computed from the unrounded exact net
                      (price * quantity * vat_bps / (10^qs * 10000))
                      instead of the already rounded line net
    WrongOracle     : the independent oracle is off by one
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  DoubleRounding,
  TotalDropsTax,
  SubtotalOffByOne,
  TaxFloor,
  LineNetCeil,
  TaxFromExactNet,
  WrongOracle

MaxLines == 3

LineSpecs == <<
  [p |-> 0,   qm |-> 1,     qs |-> 0, vat |-> 0],
  [p |-> 1,   qm |-> 1,     qs |-> 0, vat |-> 2000],
  [p |-> 3,   qm |-> 1,     qs |-> 0, vat |-> 2000],
  [p |-> 3,   qm |-> 1,     qs |-> 0, vat |-> 4999],
  [p |-> 1,   qm |-> 14999, qs |-> 4, vat |-> 2000],
  [p |-> 5,   qm |-> 5,     qs |-> 1, vat |-> 2000],
  [p |-> 15,  qm |-> 1,     qs |-> 0, vat |-> 1000],
  [p |-> 25,  qm |-> 1,     qs |-> 0, vat |-> 1000],
  [p |-> 2,   qm |-> 25,    qs |-> 2, vat |-> 2000],
  [p |-> -5,  qm |-> 1,     qs |-> 0, vat |-> 2000],
  [p |-> 7,   qm |-> 3,     qs |-> 1, vat |-> 333],
  [p |-> 100, qm |-> 1,     qs |-> 0, vat |-> 2000],
  [p |-> 12,  qm |-> 2,     qs |-> 1, vat |-> 2500]
>>
NL == 13

RECURSIVE InvExact(_)
InvExact(n) ==
  IF n = 0
  THEN << <<>> >>
  ELSE LET prev == InvExact(n - 1)
           np == Len(prev)
       IN [i \in 1..(np * NL) |->
            Append(prev[((i - 1) \div NL) + 1],
                   LineSpecs[((i - 1) % NL) + 1])]

RECURSIVE AllUpTo(_)
AllUpTo(n) ==
  IF n = 0 THEN InvExact(0) ELSE AllUpTo(n - 1) \o InvExact(n)

Invoices == AllUpTo(MaxLines)
NInv == Len(Invoices)

RECURSIVE SeqSum(_)
SeqSum(s) == IF Len(s) = 0 THEN 0 ELSE s[1] + SeqSum(Tail(s))

(* ---------------- implementation ---------------- *)

Abs(x) == IF x < 0 THEN -x ELSE x

ImplPow10(n) ==
  CASE n = 0 -> 1
    [] n = 1 -> 10
    [] n = 2 -> 100
    [] n = 3 -> 1000
    [] n = 4 -> 10000
    [] OTHER -> 1

ImplRoundOnce(num, den, mode) ==
  LET neg == num < 0
      M == Abs(num)
      q == M \div den
      r == M % den
      inc == CASE mode = "Floor" -> neg /\ r > 0
             [] mode = "Ceiling" -> (~neg) /\ r > 0
             [] OTHER -> IF 2 * r > den THEN TRUE
                         ELSE IF 2 * r < den THEN FALSE
                         ELSE q % 2 = 1
      mag == q + (IF inc THEN 1 ELSE 0)
  IN IF neg THEN -mag ELSE mag

ImplRound(num, den, mode) ==
  IF DoubleRounding /\ den >= 100 /\ den % 100 = 0
  THEN ImplRoundOnce(ImplRoundOnce(num, den \div 10, mode), 10, mode)
  ELSE ImplRoundOnce(num, den, mode)

ImplLineNet(line) ==
  ImplRound(line.p * line.qm, ImplPow10(line.qs),
            IF LineNetCeil THEN "Ceiling" ELSE "HalfEven")

ImplLineTax(line, net) ==
  IF TaxFromExactNet
  THEN ImplRound(line.p * line.qm * line.vat,
                 ImplPow10(line.qs) * 10000,
                 IF TaxFloor THEN "Floor" ELSE "HalfEven")
  ELSE ImplRound(net * line.vat, 10000,
                 IF TaxFloor THEN "Floor" ELSE "HalfEven")

ImplRun(inv) ==
  LET ns == [i \in 1..Len(inv) |-> ImplLineNet(inv[i])]
      ts == [i \in 1..Len(inv) |-> ImplLineTax(inv[i], ns[i])]
      gs == [i \in 1..Len(inv) |-> ns[i] + ts[i]]
      sub == SeqSum(ns) + (IF SubtotalOffByOne THEN 1 ELSE 0)
      tx == SeqSum(ts)
      tot == IF TotalDropsTax THEN sub ELSE sub + tx
  IN [nets |-> ns, taxes |-> ts, grosses |-> gs,
      subtotal |-> sub, taxTotal |-> tx, total |-> tot]

(* ---------------- independent oracle ---------------- *)

OraclePow10(n) ==
  CASE n = 0 -> 1
    [] n = 1 -> 10
    [] n = 2 -> 100
    [] n = 3 -> 1000
    [] n = 4 -> 10000
    [] OTHER -> 1

OracleDist(M, den, k) == Abs(M - k * den)

OracleAdmissible(M, den, neg, mode, k) ==
  LET q0 == M \div den
      qs == q0..(q0 + 1)
      floorMag == k * den <= M /\ (k + 1) * den > M
      ceilMag == k * den >= M /\ (k - 1) * den < M
      d == OracleDist(M, den, k)
  IN CASE mode = "Floor" -> IF neg THEN ceilMag ELSE floorMag
       [] mode = "Ceiling" -> IF neg THEN floorMag ELSE ceilMag
       [] OTHER ->
            /\ \A j \in qs : d <= OracleDist(M, den, j)
            /\ \A j \in qs :
                 OracleDist(M, den, j) = d => (j = k \/ k % 2 = 0)

OracleRound(num, den, mode) ==
  LET neg == num < 0
      M == Abs(num)
      q0 == M \div den
      k == CHOOSE k \in q0..(q0 + 1) :
             OracleAdmissible(M, den, neg, mode, k)
      v == IF neg THEN -k ELSE k
  IN IF WrongOracle THEN v + 1 ELSE v

OracleLineNet(line) ==
  OracleRound(line.p * line.qm, OraclePow10(line.qs), "HalfEven")

OracleLineTax(line, net) ==
  OracleRound(net * line.vat, 10000, "HalfEven")

OracleTotals(inv) ==
  LET ns == [i \in 1..Len(inv) |-> OracleLineNet(inv[i])]
      ts == [i \in 1..Len(inv) |-> OracleLineTax(inv[i], ns[i])]
      gs == [i \in 1..Len(inv) |-> ns[i] + ts[i]]
  IN [subtotal |-> SeqSum(ns), taxTotal |-> SeqSum(ts),
      total |-> SeqSum(gs)]

(* ---------------- state ---------------- *)

VARIABLES
  idx,
  lines,
  nets,
  taxes,
  grosses,
  subtotal,
  taxTotal,
  total

vars == <<idx, lines, nets, taxes, grosses, subtotal, taxTotal, total>>

TypeOk ==
  /\ idx \in 0..(NInv - 1)
  /\ Len(lines) \in 0..MaxLines
  /\ \A i \in 1..Len(lines) : lines[i] \in {LineSpecs[j] : j \in 1..NL}
  /\ Len(nets) = Len(lines)
  /\ Len(taxes) = Len(lines)
  /\ Len(grosses) = Len(lines)
  /\ nets \in [1..Len(lines) -> -1000000..1000000]
  /\ taxes \in [1..Len(lines) -> -1000000..1000000]
  /\ grosses \in [1..Len(lines) -> -1000000..1000000]
  /\ subtotal \in -1000000..1000000
  /\ taxTotal \in -1000000..1000000
  /\ total \in -1000000..1000000

Init ==
  LET inv == Invoices[1]
      r == ImplRun(inv)
  IN /\ idx = 0
     /\ lines = inv
     /\ nets = r.nets
     /\ taxes = r.taxes
     /\ grosses = r.grosses
     /\ subtotal = r.subtotal
     /\ taxTotal = r.taxTotal
     /\ total = r.total

Next ==
  LET nxt == (idx + 1) % NInv
      inv == Invoices[nxt + 1]
      r == ImplRun(inv)
  IN /\ idx' = nxt
     /\ lines' = inv
     /\ nets' = r.nets
     /\ taxes' = r.taxes
     /\ grosses' = r.grosses
     /\ subtotal' = r.subtotal
     /\ taxTotal' = r.taxTotal
     /\ total' = r.total

Spec == Init /\ [][Next]_vars

(* ---------------- invariants ---------------- *)

SubtotalIsSumNet == subtotal = SeqSum(nets)

TaxTotalIsSumTax == taxTotal = SeqSum(taxes)

TotalIsSumGross == total = SeqSum(grosses)

TotalEqualsSubtotalPlusTax == total = subtotal + taxTotal

GrossIsNetPlusTax ==
  \A i \in 1..Len(lines) : grosses[i] = nets[i] + taxes[i]

ExactMinorTotal ==
  SeqSum(grosses) = SeqSum(nets) + SeqSum(taxes)

NoDriftLoss == total = SeqSum(nets) + SeqSum(taxes)

LineNetSingleRounding ==
  \A i \in 1..Len(lines) : nets[i] = OracleLineNet(lines[i])

LineTaxSingleRounding ==
  \A i \in 1..Len(lines) : taxes[i] = OracleLineTax(lines[i], nets[i])

OracleAgreement ==
  LET o == OracleTotals(lines)
  IN /\ subtotal = o.subtotal
     /\ taxTotal = o.taxTotal
     /\ total = o.total

DeterministicRun ==
  LET r == ImplRun(lines)
  IN /\ nets = r.nets
     /\ taxes = r.taxes
     /\ grosses = r.grosses
     /\ subtotal = r.subtotal
     /\ taxTotal = r.taxTotal
     /\ total = r.total

Inv ==
  /\ TypeOk
  /\ SubtotalIsSumNet
  /\ TaxTotalIsSumTax
  /\ TotalIsSumGross
  /\ TotalEqualsSubtotalPlusTax
  /\ GrossIsNetPlusTax
  /\ ExactMinorTotal
  /\ NoDriftLoss
  /\ LineNetSingleRounding
  /\ LineTaxSingleRounding
  /\ OracleAgreement
  /\ DeterministicRun
=============================================================================
