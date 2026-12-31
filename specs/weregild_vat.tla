----------------------- MODULE weregild_vat -----------------------
(*
  Protocol-level TLA+ model of weregild's EU-27 VAT table validity (WER-11).

  Modelled from weregild/vat.blood (EU27 table, rule_for, effective_rate) and
  weregild/tax.blood (tax_on, apply):
    - EU27 is the 27 member-state VAT codes, each row carries standard,
      reduced, super-reduced and parking basis points;
    - a row is valid when its code is a member code, the standard rate is in
      1..5000 bps, every optional rate is at most the standard rate, and the
      super-reduced rate never exceeds the reduced rate;
    - the table has one unique row per member state;
    - categories select one rate (Standard, Reduced, SuperReduced, Parking,
      Zero, Exempt); reverse charge, export and exemption zero the rate;
    - tax = round_half_even(net * bps / 10000), gross = net + tax, and the
      result carries the treatment tag.

  Finite abstraction:
    all 27 country codes x 6 categories x 5 treatments x 15 net amounts in
    0..100, scanned by a deterministic index counter. Each reachable state is
    one transaction input with its computed rate, tax, gross and tag.

  Main config checks against an independent oracle:
    UniqueCodes       : 27 distinct row codes, exactly the EU-27 code set
    RangeOk           : standard in 1..5000 bps, optional rates <= standard,
                        super-reduced <= reduced
    GrossConsistent   : gross = net + tax
    ZeroTaxTagged     : reverse charge / export / exempt yield tax 0, bps 0
                        and carry their treatment tag (explicit per-treatment)
    AvailabilityOk    : a result is available exactly when the row exists and
                        the category has a rate (or the treatment is zero-rated)
    TagOk             : every result carries its treatment tag
    OracleAgreement   : result rate, tax, gross and tag equal an independent
                        oracle (distance-minimising tie-to-even tax over
                        candidate quotients, separate zero-rate, availability,
                        rate and tag maps)

  Mutants flip one flag at a time and must fail:
    DuplicateCode       : row 2 reuses row 1's code
    OutOfRangeBps       : row 1 standard rate is 5001 bps
    GrossOffByOne       : gross = net + tax + 1
    ReverseChargeTaxable: reverse charge uses the country rate instead of 0
    ExportTaxable       : export uses the country rate instead of 0
    ExemptTaxable       : exemption uses the country rate instead of 0
    MissingRateZero     : an absent optional rate becomes available at 0 bps
    MissingTag          : zero-rated treatments lose their tag
    WrongRounding       : tax truncates instead of rounding half-even
    WrongOracle         : the oracle itself is off by one (non-identity oracle)
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  DuplicateCode,
  OutOfRangeBps,
  GrossOffByOne,
  ReverseChargeTaxable,
  ExportTaxable,
  ExemptTaxable,
  MissingRateZero,
  MissingTag,
  WrongRounding,
  WrongOracle

Countries ==
  <<"AT", "BE", "BG", "CY", "CZ", "DE", "DK", "EE", "EL", "ES",
    "FI", "FR", "HR", "HU", "IE", "IT", "LT", "LU", "LV", "MT",
    "NL", "PL", "PT", "RO", "SE", "SI", "SK">>

Categories ==
  <<"Standard", "Reduced", "SuperReduced", "Parking", "Zero", "Exempt">>

Treatments ==
  <<"DomesticTaxable", "IntraEuB2BReverseCharge", "IntraEuB2C",
    "ExportZeroRated", "Exempt">>

Nets == <<0, 1, 2, 3, 4, 5, 7, 11, 13, 17, 23, 29, 37, 50, 100>>

Row(code, s, r, sr, p) ==
  [code |-> code, std |-> s, red |-> r, sup |-> sr, park |-> p]

BaseRows ==
  <<Row("AT", 2000, 1000,   0, 1300),
    Row("BE", 2100,  600,   0, 1200),
    Row("BG", 2000,  900,   0,    0),
    Row("CY", 1900,  500, 300,    0),
    Row("CZ", 2100, 1200,   0,    0),
    Row("DE", 1900,  700,   0,    0),
    Row("DK", 2500,    0,   0,    0),
    Row("EE", 2400,  900,   0,    0),
    Row("EL", 2400,  600, 400,    0),
    Row("ES", 2100, 1000, 400,    0),
    Row("FI", 2550, 1000,   0,    0),
    Row("FR", 2000,  550, 210,    0),
    Row("HR", 2500,  500,   0,    0),
    Row("HU", 2700,  500,   0,    0),
    Row("IE", 2300,  900,   0,    0),
    Row("IT", 2200,  500, 400,    0),
    Row("LT", 2100,  500,   0,    0),
    Row("LU", 1700,  800, 300, 1400),
    Row("LV", 2100,  500,   0,    0),
    Row("MT", 1800,  500,   0, 1200),
    Row("NL", 2100,  900,   0,    0),
    Row("PL", 2300,  500,   0,    0),
    Row("PT", 2300,  600,   0, 1300),
    Row("RO", 2100, 1100,   0,    0),
    Row("SE", 2500,  600,   0,    0),
    Row("SI", 2200,  500,   0,    0),
    Row("SK", 2300,  500,   0,    0)>>

Rows ==
  IF DuplicateCode
  THEN [BaseRows EXCEPT ![2].code = BaseRows[1].code]
  ELSE IF OutOfRangeBps
  THEN [BaseRows EXCEPT ![1].std = 5001]
  ELSE BaseRows

HasRow(c) == \E i \in 1..27 : Rows[i].code = c

RowOf(c) == Rows[CHOOSE i \in 1..27 : Rows[i].code = c]

MissingOptionalRate ==
  IF MissingRateZero THEN [ok |-> TRUE, bps |-> 0]
  ELSE [ok |-> FALSE, bps |-> 0]

RateInfo(row, cat) ==
  IF cat = "Standard" THEN [ok |-> TRUE, bps |-> row.std]
  ELSE IF cat = "Reduced" THEN
    IF row.red = 0 THEN MissingOptionalRate
    ELSE [ok |-> TRUE, bps |-> row.red]
  ELSE IF cat = "SuperReduced" THEN
    IF row.sup = 0 THEN MissingOptionalRate
    ELSE [ok |-> TRUE, bps |-> row.sup]
  ELSE IF cat = "Parking" THEN
    IF row.park = 0 THEN MissingOptionalRate
    ELSE [ok |-> TRUE, bps |-> row.park]
  ELSE [ok |-> TRUE, bps |-> 0]

OracleZeroRated(tr) ==
  tr \in {"IntraEuB2BReverseCharge", "ExportZeroRated", "Exempt"}

OracleCategoryAvailable(row, cat) ==
  IF cat = "Standard" THEN TRUE
  ELSE IF cat = "Reduced" THEN row.red > 0
  ELSE IF cat = "SuperReduced" THEN row.sup > 0
  ELSE IF cat = "Parking" THEN row.park > 0
  ELSE TRUE

OracleOk(c, cat, tr) ==
  HasRow(c)
  /\ (OracleZeroRated(tr) \/ OracleCategoryAvailable(RowOf(c), cat))

ImplZeroRated(tr) ==
  \/ (tr = "IntraEuB2BReverseCharge" /\ ~ReverseChargeTaxable)
  \/ (tr = "ExportZeroRated" /\ ~ExportTaxable)
  \/ (tr = "Exempt" /\ ~ExemptTaxable)

RawRate(c, cat) ==
  IF HasRow(c) THEN RateInfo(RowOf(c), cat)
  ELSE [ok |-> FALSE, bps |-> 0]

ImplRate(c, cat, tr) ==
  IF ImplZeroRated(tr)
  THEN [ok |-> TRUE, bps |-> 0]
  ELSE RawRate(c, cat)

ImplTax(net, bps) ==
  IF WrongRounding
  THEN (net * bps) \div 10000
  ELSE
    LET num == net * bps
        q == num \div 10000
        r == num % 10000
    IN IF 2 * r > 10000 THEN q + 1
       ELSE IF 2 * r < 10000 THEN q
       ELSE IF q % 2 = 0 THEN q ELSE q + 1

OracleQs(net, bps) == 0..((net * bps) \div 10000 + 1)

OracleDist(num, k) ==
  IF num >= k * 10000 THEN num - k * 10000 ELSE k * 10000 - num

OracleTax(net, bps) ==
  LET num == net * bps
      qs == OracleQs(net, bps)
      best == CHOOSE k \in qs :
                \A m \in qs :
                  m = k
                  \/ OracleDist(num, k) < OracleDist(num, m)
                  \/ (OracleDist(num, k) = OracleDist(num, m) /\ k % 2 = 0)
  IN IF WrongOracle THEN best + 1 ELSE best

OracleRawRate(c, cat) ==
  LET row == RowOf(c)
  IN IF cat = "Standard" THEN row.std
     ELSE IF cat = "Reduced" THEN row.red
     ELSE IF cat = "SuperReduced" THEN row.sup
     ELSE IF cat = "Parking" THEN row.park
     ELSE 0

OracleRateBps(c, cat, tr) ==
  IF OracleZeroRated(tr) THEN 0 ELSE OracleRawRate(c, cat)

OracleTag(tr) == tr

ImplTag(tr) ==
  IF MissingTag /\ ImplZeroRated(tr) THEN ""
  ELSE tr

NNet == Len(Nets)
NTreat == Len(Treatments)
NCat == Len(Categories)
NCountry == Len(Countries)
Total == NCountry * NCat * NTreat * NNet

InputAt(i) ==
  LET blockC == NCat * NTreat * NNet
      blockCat == NTreat * NNet
      rem1 == i % blockC
      rem2 == rem1 % blockCat
  IN [country |-> Countries[(i \div blockC) + 1],
      category |-> Categories[(rem1 \div blockCat) + 1],
      treatment |-> Treatments[(rem2 \div NNet) + 1],
      net |-> Nets[(rem2 % NNet) + 1]]

ComputeResult(c, cat, tr, n) ==
  LET info == ImplRate(c, cat, tr)
  IN IF info.ok
     THEN
       LET b == info.bps
           t == ImplTax(n, b)
       IN [ok |-> TRUE, bps |-> b, tax |-> t,
           gross |-> (IF GrossOffByOne THEN n + t + 1 ELSE n + t),
           tag |-> ImplTag(tr)]
     ELSE [ok |-> FALSE, bps |-> 0, tax |-> 0, gross |-> 0, tag |-> ""]

VARIABLES
  idx,
  country,
  category,
  treatment,
  net,
  bps,
  tax,
  gross,
  tag,
  ok

vars == <<idx, country, category, treatment, net, bps, tax, gross, tag, ok>>

TypeOk ==
  /\ idx \in 0..(Total - 1)
  /\ country \in {Countries[i] : i \in 1..NCountry}
  /\ category \in {Categories[i] : i \in 1..NCat}
  /\ treatment \in {Treatments[i] : i \in 1..NTreat}
  /\ net \in {Nets[i] : i \in 1..NNet}
  /\ ok \in BOOLEAN
  /\ bps \in 0..20000
  /\ tax \in 0..200000
  /\ gross \in 0..200000
  /\ tag \in {"", "DomesticTaxable", "IntraEuB2BReverseCharge",
              "IntraEuB2C", "ExportZeroRated", "Exempt"}

Init ==
  LET i0 == InputAt(0)
      r0 == ComputeResult(i0.country, i0.category, i0.treatment, i0.net)
  IN /\ idx = 0
     /\ country = i0.country
     /\ category = i0.category
     /\ treatment = i0.treatment
     /\ net = i0.net
     /\ ok = r0.ok
     /\ bps = r0.bps
     /\ tax = r0.tax
     /\ gross = r0.gross
     /\ tag = r0.tag

Next ==
  LET nxt == (idx + 1) % Total
      inp == InputAt(nxt)
      res == ComputeResult(inp.country, inp.category, inp.treatment, inp.net)
  IN /\ idx' = nxt
     /\ country' = inp.country
     /\ category' = inp.category
     /\ treatment' = inp.treatment
     /\ net' = inp.net
     /\ ok' = res.ok
     /\ bps' = res.bps
     /\ tax' = res.tax
     /\ gross' = res.gross
     /\ tag' = res.tag

Spec == Init /\ [][Next]_vars

FreshCodes == {Rows[i].code : i \in 1..27}

UniqueCodes ==
  /\ Cardinality(FreshCodes) = 27
  /\ FreshCodes = {Countries[i] : i \in 1..NCountry}
  /\ \A i \in 1..27 : \A j \in (i + 1)..27 : Rows[i].code /= Rows[j].code

RangeOk ==
  \A i \in 1..27 :
    LET r == Rows[i]
    IN /\ r.std \in 1..5000
       /\ r.red \in 0..r.std
       /\ r.sup \in 0..r.std
       /\ r.park \in 0..r.std
       /\ (r.red > 0 => r.sup <= r.red)

GrossConsistent == ok => gross = net + tax

ZeroTaxTagged ==
  ok =>
    /\ (treatment = "IntraEuB2BReverseCharge" =>
          (tax = 0 /\ bps = 0 /\ tag = "IntraEuB2BReverseCharge"))
    /\ (treatment = "ExportZeroRated" =>
          (tax = 0 /\ bps = 0 /\ tag = "ExportZeroRated"))
    /\ (treatment = "Exempt" =>
          (tax = 0 /\ bps = 0 /\ tag = "Exempt"))

AvailabilityOk ==
  ok = OracleOk(country, category, treatment)

TagOk == ok => tag = treatment

OracleAgreement ==
  ok =>
    /\ bps = OracleRateBps(country, category, treatment)
    /\ tax = OracleTax(net, bps)
    /\ gross = net + OracleTax(net, bps)
    /\ tag = OracleTag(treatment)

Inv ==
  /\ TypeOk
  /\ UniqueCodes
  /\ RangeOk
  /\ GrossConsistent
  /\ ZeroTaxTagged
  /\ AvailabilityOk
  /\ TagOk
  /\ OracleAgreement
=============================================================================
