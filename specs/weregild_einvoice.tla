----------------------- MODULE weregild_einvoice -----------------------
(*
  Protocol-level TLA+ model of weregild's UBL 2.1 / EN 16931 e-invoice XML
  emitter and its independent validator oracle (WER-31).

  Modelled from weregild/einvoice.blood (escape_xml, valid_issue_date,
  xml_text_ok, party_checked, to_ubl):

    - a finite scenario is one invoice record: status, number, currency
      code (EUR/JPY/KWD with 2/0/3 minor digits), issue date, seller and
      buyer parties, and 0..2 lines with a description, quantity in tenths,
      unit price in minor units and a VAT rate in basis points;
    - line net = round_half_even(price * qty_tenths, 10); line tax =
      round_half_even(net * vat_bps, 10000); subtotal = sum of nets,
      tax total = sum of line taxes, total = subtotal + tax;
    - an accepted invoice renders a flat UBL element tree: cbc:ID,
      cbc:IssueDate, cbc:DocumentCurrencyCode, both parties, the tax total,
      the four legal monetary totals and one line block per line; every
      text leaf passes through XML escaping of the five metacharacters;
    - the emitter refuses a void invoice or an empty invoice
      (EmptyInvoice), a blank number (MissingNumber), a blank party field
      (MissingPartyName / MissingPartyVat / MissingPartyCountry) and a date
      that is not a real calendar day YYYY-MM-DD (BadIssueDate).

  Independent validator oracle (never calls the emitter predicates or its
  tree, and owned by the marked oracle blocks):
    ParseXml scans the emitted document string left to right, splitting
    the declaration, root open tag, leaf open tags with attributes, leaf
    text and closing tags, and reports a parse failure when the structure
    is not well-formed. OracleLeaves re-derives the expected element
    sequence from the scenario with its own right-to-left escape and its
    own rounding and party/date oracles (own digit parser and digit set,
    days-in-month table, both-party blank checks). SafeEntityText checks
    that parsed text carries no raw '<' or '>' and that every '&' begins
    one of the five predefined entities. OracleOk compares the parsed
    document with OracleLeaves and checks the refusal outcome against
    OracleStatus. The oracle shares no implementation helper: it owns
    ODigitVal, ODigitSet, OLeapOf, OMonthDays, ONum, OracleValidDate,
    OEscChar, OracleEsc, SafeEntityText, ORound, OInt/OPad/OPriceText,
    OLineNet, OSubtotal/OTaxTotal/OTotal, OracleStatus, ODecl/ORootOpen/
    ORootClose, OAttr, ParseXml/ParseLeaves, OracleLeaves and OracleOk.
    WrongOracle perturbs the oracle's tax-total expectation so the
    non-identity mutant proves OracleAgreement is not an identity copy of
    the implementation predicates.

  Main config checks:
    TypeOk              : index in 1..NCases and output is ToUbl(case, 1)
    RefusalsTyped       : accepted/refused matches OracleStatus and every
                          refusal carries the typed error name
    Deterministic       : ToUbl(case, 1) = ToUbl(case, 2)
    TotalsMatch         : emitted tax total, subtotal, exclusive, inclusive
                          and payable amounts equal the invoice arithmetic
    LinesMatch          : one InvoiceLine per line with its net, name,
                          quantity, VAT percent and unit price
    EscapingSafe        : every parsed text leaf is entity-safe (no raw
                          '<' '>' and every '&' starts a predefined entity)
                          and every tree text leaf escapes to a safe string
    DocWellFormed       : declaration, root open tag, ordered tags and
                          closing tag parse cleanly
    OracleAgreement     : OracleOk(case, output) = ImplementationOk(case,
                          output) predicate by predicate

  Mutants flip one flag at a time and must fail:
    UnescapedAmpersand     : '&' is emitted raw instead of &amp;
    TotalsMismatch         : TaxAmount is one minor unit too high
    MissingLineNet         : the per-line LineExtensionAmount is omitted
    WrongTotal             : PayableAmount is one minor unit too high
    EmptyNumberAccepted    : a blank invoice number is accepted
    NondeterministicOutput : the document carries the render call index
    WrongOracle            : the oracle expects TaxAmount one minor unit high
    WrongEscapeMap         : the implementation escapes '<' as &LT;
    WrongPriceFormat       : the implementation formats amounts with a comma
    WrongQuantityFormat    : the implementation prints raw quantity tenths
    WrongRounding          : the implementation truncates instead of half-even
    WrongBlank             : the implementation treats only '' as blank
    WrongLeap              : the implementation never accepts a leap day
    WrongAttr              : the implementation spells currencyId lower-case
    WrongDigitVal          : the implementation date digit parser maps '4' to 5
                             (invisible to the old oracle that shared DigitVal)
    SwapParties            : the buyer party leaves precede the seller party
                             leaves (a UBL order defect only OracleAgreement
                             catches)
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  UnescapedAmpersand,
  TotalsMismatch,
  MissingLineNet,
  WrongTotal,
  EmptyNumberAccepted,
  NondeterministicOutput,
  WrongOracle,
  WrongEscapeMap,
  WrongPriceFormat,
  WrongQuantityFormat,
  WrongRounding,
  WrongBlank,
  WrongLeap,
  WrongAttr,
  WrongDigitVal,
  SwapParties

VARIABLES
  idx,
  out

vars == <<idx, out>>

(* ---------------- string and digit helpers ---------------- *)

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

RECURSIVE NatToStr(_)
NatToStr(n) ==
  IF n < 10 THEN DigitStr(n)
  ELSE NatToStr(n \div 10) \o DigitStr(n % 10)

Pad2(n) == IF n < 10 THEN "0" \o NatToStr(n) ELSE NatToStr(n)
Pad3(n) == IF n < 10 THEN "00" \o NatToStr(n)
           ELSE IF n < 100 THEN "0" \o NatToStr(n)
           ELSE NatToStr(n)

RECURSIVE FindFrom(_, _, _)
FindFrom(s, sub, i) ==
  IF i + Len(sub) - 1 > Len(s)
  THEN 0
  ELSE IF SubSeq(s, i, i + Len(sub) - 1) = sub
       THEN i
       ELSE FindFrom(s, sub, i + 1)

Find(s, sub) == FindFrom(s, sub, 1)

StartsWith(s, pre) ==
  Len(s) >= Len(pre) /\ SubSeq(s, 1, Len(pre)) = pre

EndsWith(s, suf) ==
  Len(s) >= Len(suf) /\ SubSeq(s, Len(s) - Len(suf) + 1, Len(s)) = suf

RECURSIVE IsBlankRec(_, _)
IsBlankRec(s, i) ==
  IF i > Len(s) THEN TRUE
  ELSE IF SubSeq(s, i, i) \in {" ", "\t", "\n", "\r"}
       THEN IsBlankRec(s, i + 1)
       ELSE FALSE

IsBlank(s) == IF WrongBlank THEN Len(s) = 0 ELSE IsBlankRec(s, 1)

(* ORACLE-BEGIN *)
OBlank(s) == \A i \in 1..Len(s):
               SubSeq(s, i, i) \in {" ", "\t", "\n", "\r"}
(* ORACLE-END *)

DigitSet == {"0", "1", "2", "3", "4", "5", "6", "7", "8", "9"}

DigitVal(c) ==
  IF WrongDigitVal /\ c = "4" THEN 5
  ELSE CASE c = "0" -> 0
    [] c = "1" -> 1
    [] c = "2" -> 2
    [] c = "3" -> 3
    [] c = "4" -> 4
    [] c = "5" -> 5
    [] c = "6" -> 6
    [] c = "7" -> 7
    [] c = "8" -> 8
    [] c = "9" -> 9
    [] OTHER -> 0

NumAt(s, i, w) ==
  IF w = 4
  THEN DigitVal(SubSeq(s, i, i)) * 1000
       + DigitVal(SubSeq(s, i + 1, i + 1)) * 100
       + DigitVal(SubSeq(s, i + 2, i + 2)) * 10
       + DigitVal(SubSeq(s, i + 3, i + 3))
  ELSE DigitVal(SubSeq(s, i, i)) * 10
       + DigitVal(SubSeq(s, i + 1, i + 1))

LeapOf(y) == IF WrongLeap THEN FALSE
             ELSE (y % 4 = 0 /\ y % 100 # 0) \/ y % 400 = 0

DaysIn(m, y) ==
  IF m = 2 THEN (IF LeapOf(y) THEN 29 ELSE 28)
  ELSE IF m \in {4, 6, 9, 11} THEN 30
  ELSE 31

ValidDate(s) ==
  IF Len(s) # 10 THEN FALSE
  ELSE IF SubSeq(s, 5, 5) # "-" \/ SubSeq(s, 8, 8) # "-" THEN FALSE
  ELSE IF \E i \in {1, 2, 3, 4, 6, 7, 9, 10} : SubSeq(s, i, i) \notin DigitSet
  THEN FALSE
  ELSE LET y == NumAt(s, 1, 4)
           m == NumAt(s, 6, 2)
           d == NumAt(s, 9, 2)
       IN y >= 1 /\ m >= 1 /\ m <= 12 /\ d >= 1 /\ d <= DaysIn(m, y)

(* Independent oracle date validator: own digit parser, digit set, leap rule
   and month-length table rather than the implementation branch ladder. *)
(* ORACLE-BEGIN *)
ODigitVal(c) ==
  IF c = "0" THEN 0
  ELSE IF c = "1" THEN 1
  ELSE IF c = "2" THEN 2
  ELSE IF c = "3" THEN 3
  ELSE IF c = "4" THEN 4
  ELSE IF c = "5" THEN 5
  ELSE IF c = "6" THEN 6
  ELSE IF c = "7" THEN 7
  ELSE IF c = "8" THEN 8
  ELSE IF c = "9" THEN 9
  ELSE 0

ODigitSet == {"0", "1", "2", "3", "4", "5", "6", "7", "8", "9"}

OLeapOf(y) == IF y % 400 = 0 THEN TRUE
              ELSE IF y % 100 = 0 THEN FALSE
              ELSE y % 4 = 0

OMonthDays == <<31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31>>

RECURSIVE Pow10(_)
Pow10(n) == IF n <= 0 THEN 1 ELSE 10 * Pow10(n - 1)

RECURSIVE ONum(_, _, _)
ONum(s, i, n) ==
  IF n = 0 THEN 0
  ELSE ODigitVal(SubSeq(s, i, i)) * Pow10(n - 1) + ONum(s, i + 1, n - 1)

OracleValidDate(s) ==
  IF Len(s) # 10 THEN FALSE
  ELSE IF SubSeq(s, 5, 5) # "-" \/ SubSeq(s, 8, 8) # "-" THEN FALSE
  ELSE IF \E i \in {1, 2, 3, 4, 6, 7, 9, 10} : SubSeq(s, i, i) \notin ODigitSet
  THEN FALSE
  ELSE LET y == ONum(s, 1, 4)
           m == ONum(s, 6, 2)
           d == ONum(s, 9, 2)
       IN IF y < 1 \/ m < 1 \/ m > 12 THEN FALSE
          ELSE LET lim == OMonthDays[m]
                          + (IF m = 2 /\ OLeapOf(y) THEN 1 ELSE 0)
               IN d >= 1 /\ d <= lim
(* ORACLE-END *)

(* ---------------- XML escaping ---------------- *)

MapChar(c) ==
  IF WrongEscapeMap /\ c = "<" THEN "&LT;"
  ELSE CASE c = "&" -> "&amp;"
    [] c = "<" -> "&lt;"
    [] c = ">" -> "&gt;"
    [] c = "\"" -> "&quot;"
    [] c = "'" -> "&apos;"
    [] OTHER -> c

ImplChar(c) == IF UnescapedAmpersand /\ c = "&" THEN "&" ELSE MapChar(c)

(* ORACLE-BEGIN *)
OEscChar(c) ==
  IF c = "&" THEN "&amp;"
  ELSE IF c = "<" THEN "&lt;"
  ELSE IF c = ">" THEN "&gt;"
  ELSE IF c = "\"" THEN "&quot;"
  ELSE IF c = "'" THEN "&apos;"
  ELSE c
(* ORACLE-END *)

RECURSIVE EscRec(_, _)
EscRec(s, i) ==
  IF i > Len(s) THEN ""
  ELSE ImplChar(SubSeq(s, i, i)) \o EscRec(s, i + 1)

EscapeXml(s) == EscRec(s, 1)

(* ORACLE-BEGIN *)
RECURSIVE OracleEscUpTo(_, _)
OracleEscUpTo(s, i) ==
  IF i = 0 THEN ""
  ELSE OracleEscUpTo(s, i - 1) \o OEscChar(SubSeq(s, i, i))

OracleEsc(s) == OracleEscUpTo(s, Len(s))

AtPrefix(s, i, p) ==
  i + Len(p) - 1 <= Len(s) /\ SubSeq(s, i, i + Len(p) - 1) = p

RECURSIVE SafeAt(_, _)
SafeAt(s, i) ==
  IF i > Len(s) THEN TRUE
  ELSE IF SubSeq(s, i, i) \in {"<", ">"} THEN FALSE
  ELSE IF SubSeq(s, i, i) = "&"
       THEN IF AtPrefix(s, i, "&amp;") THEN SafeAt(s, i + 5)
            ELSE IF AtPrefix(s, i, "&lt;") THEN SafeAt(s, i + 4)
            ELSE IF AtPrefix(s, i, "&gt;") THEN SafeAt(s, i + 4)
            ELSE IF AtPrefix(s, i, "&quot;") THEN SafeAt(s, i + 6)
            ELSE IF AtPrefix(s, i, "&apos;") THEN SafeAt(s, i + 6)
            ELSE FALSE
       ELSE SafeAt(s, i + 1)

SafeEntityText(s) == SafeAt(s, 1)
(* ORACLE-END *)

(* ---------------- rounding and amount text ---------------- *)

RoundHalfEven(num, den) ==
  IF WrongRounding THEN num \div den
  ELSE LET q == num \div den
           r == num % den
       IN IF 2 * r > den THEN q + 1
          ELSE IF 2 * r < den THEN q
          ELSE IF q % 2 = 0 THEN q ELSE q + 1

(* ORACLE-BEGIN *)
ORound(num, den) ==
  LET q == num \div den
      twice == 2 * (num % den)
  IN IF twice > den THEN q + 1
     ELSE IF twice < den THEN q
     ELSE q + (q % 2)
(* ORACLE-END *)

MinorOf(code) ==
  CASE code = "EUR" -> 2
    [] code = "JPY" -> 0
    [] code = "KWD" -> 3
    [] OTHER -> 2

PriceText(minor, code) ==
  IF WrongPriceFormat
  THEN NatToStr(minor \div 100) \o "," \o Pad2(minor % 100)
  ELSE CASE MinorOf(code) = 0 -> NatToStr(minor)
    [] MinorOf(code) = 2 ->
         NatToStr(minor \div 100) \o "." \o Pad2(minor % 100)
    [] OTHER ->
         NatToStr(minor \div 1000) \o "." \o Pad3(minor % 1000)

PercentText(bps) == NatToStr(bps \div 100) \o "." \o Pad2(bps % 100)

QuantityText(qtyTenths) ==
  IF WrongQuantityFormat THEN NatToStr(qtyTenths)
  ELSE IF qtyTenths % 10 = 0 THEN NatToStr(qtyTenths \div 10)
  ELSE NatToStr(qtyTenths \div 10) \o "." \o NatToStr(qtyTenths % 10)

(* Independent oracle formatting: own digit writer, padding and minor table. *)

(* ORACLE-BEGIN *)
ODigit(d) ==
  IF d = 0 THEN "0"
  ELSE IF d = 1 THEN "1"
  ELSE IF d = 2 THEN "2"
  ELSE IF d = 3 THEN "3"
  ELSE IF d = 4 THEN "4"
  ELSE IF d = 5 THEN "5"
  ELSE IF d = 6 THEN "6"
  ELSE IF d = 7 THEN "7"
  ELSE IF d = 8 THEN "8"
  ELSE IF d = 9 THEN "9"
  ELSE "?"

RECURSIVE OInt(_)
OInt(n) == IF n < 10 THEN ODigit(n) ELSE OInt(n \div 10) \o ODigit(n % 10)

OPad2(n) == IF n < 10 THEN "0" \o OInt(n) ELSE OInt(n)
OPad3(n) == IF n < 10 THEN "00" \o OInt(n)
           ELSE IF n < 100 THEN "0" \o OInt(n)
           ELSE OInt(n)

OMinorOf(code) ==
  IF code = "JPY" THEN 0 ELSE IF code = "KWD" THEN 3 ELSE 2

OPriceText(minor, code) ==
  CASE OMinorOf(code) = 0 -> OInt(minor)
    [] OMinorOf(code) = 2 ->
         OInt(minor \div 100) \o "." \o OPad2(minor % 100)
    [] OTHER ->
         OInt(minor \div 1000) \o "." \o OPad3(minor % 1000)

OPercentText(bps) == OInt(bps \div 100) \o "." \o OPad2(bps % 100)

OQuantityText(qtyTenths) ==
  IF qtyTenths % 10 = 0 THEN OInt(qtyTenths \div 10)
  ELSE OInt(qtyTenths \div 10) \o "." \o OInt(qtyTenths % 10)

(* Independent oracle invoice arithmetic. *)

OLineNet(l) == ORound(l.price * l.qty, 10)
OLineTax(l) == ORound(OLineNet(l) * l.bps, 10000)

RECURSIVE OSum(_, _)
OSum(seq, i) ==
  IF i > Len(seq) THEN 0 ELSE seq[i] + OSum(seq, i + 1)

ONets(sc) == [i \in 1..Len(sc.lines) |-> OLineNet(sc.lines[i])]
OTaxes(sc) == [i \in 1..Len(sc.lines) |-> OLineTax(sc.lines[i])]

OSubtotal(sc) == OSum(ONets(sc), 1)
OTaxTotal(sc) == OSum(OTaxes(sc), 1)
OTotal(sc) == OSubtotal(sc) + OTaxTotal(sc)
(* ORACLE-END *)

(* ---------------- finite invoice scenarios ---------------- *)

PartyRow(name, vat, country) == [name |-> name, vat |-> vat, country |-> country]
LineRow(desc, qty, price, bps) ==
  [desc |-> desc, qty |-> qty, price |-> price, bps |-> bps]

SellerSafe == PartyRow("Weregild SARL", "FR12345678901", "FR")
BuyerSafe == PartyRow("Client GmbH", "DE987654321", "DE")

CaseRow(status, number, cur, date, seller, buyer, lines) ==
  [status |-> status, number |-> number, cur |-> cur, date |-> date,
   seller |-> seller, buyer |-> buyer, lines |-> lines]

Cases ==
  << (* 1: EUR issued, two lines, matches the blood fixture totals *)
     CaseRow("Issued", "INV-000001", "EUR", "2026-12-31", SellerSafe, BuyerSafe,
             << LineRow("Hosting", 35, 1999, 2000),
                LineRow("Support", 10, 1000, 1000) >>),
     (* 2: every text field carries XML metacharacters, leap day *)
     CaseRow("Issued", "INV&<1>", "EUR", "2024-02-29",
             PartyRow("Louis & Co <FR>", "FR\"123\"'", "FR"),
             PartyRow("A&B <DE>", "DE&1", "DE"),
             << LineRow("A&B <x> \"q\" 'p'", 10, 500, 2000) >>),
     (* 3: JPY draft invoice, zero-decimal currency *)
     CaseRow("Draft", "J-1", "JPY", "2027-01-01", SellerSafe, BuyerSafe,
             << LineRow("Consulting", 20, 1000, 1000) >>),
     (* 4: KWD issued invoice, three-decimal currency, half-even net *)
     CaseRow("Issued", "K-9", "KWD", "2026-06-30", SellerSafe, BuyerSafe,
             << LineRow("Freight", 15, 12345, 500) >>),
     (* 5: voided invoice with lines -> EmptyInvoice *)
     CaseRow("Void", "V-1", "EUR", "2026-12-31", SellerSafe, BuyerSafe,
             << LineRow("Hosting", 10, 1000, 2000) >>),
     (* 6: empty invoice -> EmptyInvoice *)
     CaseRow("Draft", "E-1", "EUR", "2026-12-31", SellerSafe, BuyerSafe, << >>),
     (* 7: blank number -> MissingNumber *)
     CaseRow("Issued", "   ", "EUR", "2026-12-31", SellerSafe, BuyerSafe,
             << LineRow("Hosting", 10, 1000, 2000) >>),
     (* 8: seller without a name -> MissingPartyName *)
     CaseRow("Issued", "N-8", "EUR", "2026-12-31",
             PartyRow("", "FR12345678901", "FR"), BuyerSafe,
             << LineRow("Hosting", 10, 1000, 2000) >>),
     (* 9: buyer without a VAT id -> MissingPartyVat *)
     CaseRow("Issued", "N-9", "EUR", "2026-12-31", SellerSafe,
             PartyRow("Client GmbH", "  ", "DE"),
             << LineRow("Hosting", 10, 1000, 2000) >>),
     (* 10: buyer without a country -> MissingPartyCountry *)
     CaseRow("Issued", "N-10", "EUR", "2026-12-31", SellerSafe,
             PartyRow("Client GmbH", "DE987654321", ""),
             << LineRow("Hosting", 10, 1000, 2000) >>),
     (* 11: non-leap February 29 -> BadIssueDate *)
     CaseRow("Issued", "N-11", "EUR", "2026-02-29", SellerSafe, BuyerSafe,
             << LineRow("Hosting", 10, 1000, 2000) >>),
     (* 12: wrong date shape -> BadIssueDate *)
     CaseRow("Issued", "N-12", "EUR", "31/12/2026", SellerSafe, BuyerSafe,
             << LineRow("Hosting", 10, 1000, 2000) >>),
     (* 13: year zero -> BadIssueDate *)
     CaseRow("Issued", "N-13", "EUR", "0000-01-01", SellerSafe, BuyerSafe,
             << LineRow("Hosting", 10, 1000, 2000) >>),
     (* 14: month 13 -> BadIssueDate *)
     CaseRow("Issued", "N-14", "EUR", "2026-13-01", SellerSafe, BuyerSafe,
             << LineRow("Hosting", 10, 1000, 2000) >>),
     (* 15: April 31 -> BadIssueDate *)
     CaseRow("Issued", "N-15", "EUR", "2026-04-31", SellerSafe, BuyerSafe,
             << LineRow("Hosting", 10, 1000, 2000) >>) >>

NCases == Len(Cases)
CaseAt(i) == Cases[i]

(* ---------------- invoice arithmetic ---------------- *)

LineNet(l) == RoundHalfEven(l.price * l.qty, 10)
LineTax(l) == RoundHalfEven(LineNet(l) * l.bps, 10000)

RECURSIVE SumSeq(_, _)
SumSeq(seq, i) ==
  IF i > Len(seq) THEN 0 ELSE seq[i] + SumSeq(seq, i + 1)

Nets(sc) == [i \in 1..Len(sc.lines) |-> LineNet(sc.lines[i])]
Taxes(sc) == [i \in 1..Len(sc.lines) |-> LineTax(sc.lines[i])]

Subtotal(sc) == SumSeq(Nets(sc), 1)
TaxTotal(sc) == SumSeq(Taxes(sc), 1)
Total(sc) == Subtotal(sc) + TaxTotal(sc)

(* ---------------- implementation refusal ---------------- *)

ImplAccept(sc) ==
  /\ sc.status # "Void"
  /\ Len(sc.lines) > 0
  /\ ~(IsBlank(sc.number) /\ ~EmptyNumberAccepted)
  /\ ~IsBlank(sc.seller.name)
  /\ ~IsBlank(sc.seller.vat)
  /\ ~IsBlank(sc.seller.country)
  /\ ~IsBlank(sc.buyer.name)
  /\ ~IsBlank(sc.buyer.vat)
  /\ ~IsBlank(sc.buyer.country)
  /\ ValidDate(sc.date)

ImplErr(sc) ==
  IF sc.status = "Void" \/ Len(sc.lines) = 0 THEN "EmptyInvoice"
  ELSE IF IsBlank(sc.number) THEN "MissingNumber"
  ELSE IF IsBlank(sc.seller.name) \/ IsBlank(sc.buyer.name) THEN "MissingPartyName"
  ELSE IF IsBlank(sc.seller.vat) \/ IsBlank(sc.buyer.vat) THEN "MissingPartyVat"
  ELSE IF IsBlank(sc.seller.country) \/ IsBlank(sc.buyer.country) THEN "MissingPartyCountry"
  ELSE "BadIssueDate"

(* ORACLE-BEGIN *)
OracleStatus(sc) ==
  IF sc.status = "Void" \/ Len(sc.lines) = 0 THEN "EmptyInvoice"
  ELSE IF OBlank(sc.number) THEN "MissingNumber"
  ELSE IF OBlank(sc.seller.name) \/ OBlank(sc.buyer.name) THEN "MissingPartyName"
  ELSE IF OBlank(sc.seller.vat) \/ OBlank(sc.buyer.vat) THEN "MissingPartyVat"
  ELSE IF OBlank(sc.seller.country) \/ OBlank(sc.buyer.country) THEN "MissingPartyCountry"
  ELSE IF OracleValidDate(sc.date) THEN "OK"
  ELSE "BadIssueDate"
(* ORACLE-END *)

(* ---------------- implementation element tree ---------------- *)

Decl == "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
RootOpen ==
  "<Invoice xmlns=\"urn:oasis:names:specification:ubl:schema:xsd:Invoice-2\" xmlns:cac=\"urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2\" xmlns:cbc=\"urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2\">"
RootClose == "</Invoice>"

(* ORACLE-BEGIN *)
ODecl == "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
ORootOpen ==
  "<Invoice xmlns=\"urn:oasis:names:specification:ubl:schema:xsd:Invoice-2\" xmlns:cac=\"urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2\" xmlns:cbc=\"urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2\">"
ORootClose == "</Invoice>"
(* ORACLE-END *)

Leaf(slot, tag, attrs, raw) ==
  [slot |-> slot, tag |-> tag, attrs |-> attrs, raw |-> raw]

Attr(code) == IF WrongAttr THEN "currencyId=\"" \o code \o "\""
              ELSE "currencyID=\"" \o code \o "\""

(* ORACLE-BEGIN *)
OAttr(code) == "currencyID=\"" \o code \o "\""
(* ORACLE-END *)

PartyLeaves(prefix, p) ==
  << Leaf(prefix \o ".name", "cbc:Name", "", p.name),
     Leaf(prefix \o ".vat", "cbc:CompanyID", "", p.vat),
     Leaf(prefix \o ".country", "cbc:IdentificationCode", "", p.country) >>

LineLeafSet(sc, k) ==
  LET l == sc.lines[k]
      pre == "line" \o NatToStr(k)
      ext == Leaf(pre \o ".ext", "cbc:LineExtensionAmount", Attr(sc.cur),
                  PriceText(LineNet(l), sc.cur))
      head == << Leaf(pre \o ".id", "cbc:ID", "", NatToStr(k)),
                 Leaf(pre \o ".qty", "cbc:InvoicedQuantity", "unitCode=\"C62\"",
                      QuantityText(l.qty)) >>
      tail == << Leaf(pre \o ".name", "cbc:Name", "", l.desc),
                Leaf(pre \o ".percent", "cbc:Percent", "", PercentText(l.bps)),
                Leaf(pre \o ".price", "cbc:PriceAmount", Attr(sc.cur),
                     PriceText(l.price, sc.cur)) >>
  IN IF MissingLineNet THEN head \o tail ELSE head \o << ext >> \o tail

RECURSIVE LineLeavesRec(_, _, _)
LineLeavesRec(sc, k, acc) ==
  IF k > Len(sc.lines)
  THEN acc
  ELSE LineLeavesRec(sc, k + 1, acc \o LineLeafSet(sc, k))

LineLeaves(sc) == LineLeavesRec(sc, 1, << >>)

TaxText(sc) ==
  PriceText(TaxTotal(sc) + (IF TotalsMismatch THEN 1 ELSE 0), sc.cur)

PayableText(sc) ==
  PriceText(Total(sc) + (IF WrongTotal THEN 1 ELSE 0), sc.cur)

Leaves(sc, call) ==
  << Leaf("id", "cbc:ID", "", sc.number),
     Leaf("date", "cbc:IssueDate", "", sc.date),
     Leaf("cur", "cbc:DocumentCurrencyCode", "", sc.cur) >>
  \o (IF SwapParties
      THEN PartyLeaves("buyer", sc.buyer) \o PartyLeaves("seller", sc.seller)
      ELSE PartyLeaves("seller", sc.seller) \o PartyLeaves("buyer", sc.buyer))
  \o << Leaf("tax", "cbc:TaxAmount", Attr(sc.cur), TaxText(sc)),
        Leaf("lm.ext", "cbc:LineExtensionAmount", Attr(sc.cur),
             PriceText(Subtotal(sc), sc.cur)),
        Leaf("lm.excl", "cbc:TaxExclusiveAmount", Attr(sc.cur),
             PriceText(Subtotal(sc), sc.cur)),
        Leaf("lm.incl", "cbc:TaxInclusiveAmount", Attr(sc.cur),
             PriceText(Total(sc), sc.cur)),
        Leaf("lm.payable", "cbc:PayableAmount", Attr(sc.cur),
             PayableText(sc)) >>
  \o LineLeaves(sc)
  \o (IF NondeterministicOutput
      THEN << Leaf("note", "cbc:Note", "", "render " \o NatToStr(call)) >>
      ELSE << >>)

RenderLeaf(l) ==
  "<" \o l.tag \o (IF l.attrs = "" THEN "" ELSE " " \o l.attrs) \o ">"
  \o EscapeXml(l.raw)
  \o "</" \o l.tag \o ">"

RECURSIVE RenderLeaves(_, _)
RenderLeaves(seq, i) ==
  IF i > Len(seq) THEN ""
  ELSE RenderLeaf(seq[i]) \o RenderLeaves(seq, i + 1)

Render(sc, call) ==
  Decl \o RootOpen \o RenderLeaves(Leaves(sc, call), 1) \o RootClose

ToUbl(sc, call) ==
  IF ImplAccept(sc)
  THEN [ok |-> TRUE, err |-> "", tree |-> Leaves(sc, call),
        xml |-> Render(sc, call)]
  ELSE [ok |-> FALSE, err |-> ImplErr(sc), tree |-> << >>, xml |-> ""]

(* ---------------- independent XML parser and oracle ---------------- *)

(* ORACLE-BEGIN *)
SplitOpen(openTag) ==
  LET p == Find(openTag, " ")
  IN IF p = 0 THEN [tag |-> openTag, attrs |-> ""]
     ELSE [tag |-> SubSeq(openTag, 1, p - 1),
           attrs |-> SubSeq(openTag, p + 1, Len(openTag))]

RECURSIVE ParseLeaves(_, _, _, _)
ParseLeaves(s, i, stop, acc) ==
  IF i > stop
  THEN [ok |-> TRUE, leaves |-> acc]
  ELSE IF SubSeq(s, i, i) # "<"
       THEN [ok |-> FALSE, leaves |-> acc]
  ELSE LET j == FindFrom(s, ">", i)
       IN IF j = 0
          THEN [ok |-> FALSE, leaves |-> acc]
          ELSE LET openTag == SubSeq(s, i + 1, j - 1)
                   k == FindFrom(s, "<", j + 1)
               IN IF k = 0
                  THEN [ok |-> FALSE, leaves |-> acc]
                  ELSE LET text == IF k = j + 1 THEN ""
                                      ELSE SubSeq(s, j + 1, k - 1)
                           m == FindFrom(s, ">", k + 1)
                       IN IF m = 0
                          THEN [ok |-> FALSE, leaves |-> acc]
                          ELSE LET close == SubSeq(s, k, m)
                                   op == SplitOpen(openTag)
                               IN IF close # "</" \o op.tag \o ">"
                                  THEN [ok |-> FALSE, leaves |-> acc]
                                  ELSE ParseLeaves(
                                         s, m + 1, stop,
                                         Append(acc,
                                                [tag |-> op.tag,
                                                 attrs |-> op.attrs,
                                                 text |-> text]))

ParseXml(xml) ==
  LET pre == ODecl \o ORootOpen
      n == Len(xml)
  IN IF n < Len(pre) + Len(ORootClose)
        \/ SubSeq(xml, 1, Len(pre)) # pre
        \/ SubSeq(xml, n - Len(ORootClose) + 1, n) # ORootClose
     THEN [ok |-> FALSE, leaves |-> << >>]
     ELSE ParseLeaves(xml, Len(pre) + 1,
                      n - Len(ORootClose), << >>)

OracleLeaf(tag, attrs, raw) ==
  [tag |-> tag, attrs |-> attrs, text |-> OracleEsc(raw)]

OracleParty(prefix, p) ==
  << OracleLeaf("cbc:Name", "", p.name),
     OracleLeaf("cbc:CompanyID", "", p.vat),
     OracleLeaf("cbc:IdentificationCode", "", p.country) >>

OracleLine(sc, k) ==
  LET l == sc.lines[k]
  IN << OracleLeaf("cbc:ID", "", OInt(k)),
        OracleLeaf("cbc:InvoicedQuantity", "unitCode=\"C62\"",
                   OQuantityText(l.qty)),
        OracleLeaf("cbc:LineExtensionAmount", OAttr(sc.cur),
                   OPriceText(OLineNet(l), sc.cur)),
        OracleLeaf("cbc:Name", "", l.desc),
        OracleLeaf("cbc:Percent", "", OPercentText(l.bps)),
        OracleLeaf("cbc:PriceAmount", OAttr(sc.cur),
                   OPriceText(l.price, sc.cur)) >>

RECURSIVE OracleLinesRec(_, _, _)
OracleLinesRec(sc, k, acc) ==
  IF k > Len(sc.lines)
  THEN acc
  ELSE OracleLinesRec(sc, k + 1, acc \o OracleLine(sc, k))

OracleLeaves(sc) ==
  << OracleLeaf("cbc:ID", "", sc.number),
     OracleLeaf("cbc:IssueDate", "", sc.date),
     OracleLeaf("cbc:DocumentCurrencyCode", "", sc.cur) >>
  \o OracleParty("seller", sc.seller)
  \o OracleParty("buyer", sc.buyer)
  \o << OracleLeaf("cbc:TaxAmount", OAttr(sc.cur),
                   OPriceText(OTaxTotal(sc)
                              + (IF WrongOracle THEN 1 ELSE 0), sc.cur)),
        OracleLeaf("cbc:LineExtensionAmount", OAttr(sc.cur),
                   OPriceText(OSubtotal(sc), sc.cur)),
        OracleLeaf("cbc:TaxExclusiveAmount", OAttr(sc.cur),
                   OPriceText(OSubtotal(sc), sc.cur)),
        OracleLeaf("cbc:TaxInclusiveAmount", OAttr(sc.cur),
                   OPriceText(OTotal(sc), sc.cur)),
        OracleLeaf("cbc:PayableAmount", OAttr(sc.cur),
                   OPriceText(OTotal(sc), sc.cur)) >>
  \o OracleLinesRec(sc, 1, << >>)

CompareLeaves(actual, expected) ==
  /\ Len(actual) = Len(expected)
  /\ \A i \in 1..Len(actual):
       /\ actual[i].tag = expected[i].tag
       /\ actual[i].attrs = expected[i].attrs
       /\ actual[i].text = expected[i].text

OracleAcceptedOk(sc, res) ==
  LET p == ParseXml(res.xml)
  IN /\ p.ok
     /\ CompareLeaves(p.leaves, OracleLeaves(sc))
     /\ \A i \in 1..Len(p.leaves): SafeEntityText(p.leaves[i].text)

OracleOk(sc, res) ==
  LET exp == OracleStatus(sc)
  IN /\ res.ok = (exp = "OK")
     /\ IF res.ok THEN OracleAcceptedOk(sc, res) ELSE res.err = exp
(* ORACLE-END *)

(* ---------------- implementation predicates ---------------- *)

RECURSIVE FindSlotRec(_, _, _)
FindSlotRec(tree, i, slot) ==
  IF i > Len(tree) THEN "?MISSING"
  ELSE IF tree[i].slot = slot THEN tree[i].raw
  ELSE FindSlotRec(tree, i + 1, slot)

SlotRaw(tree, slot) == FindSlotRec(tree, 1, slot)

TotalsMatch(sc, res) ==
  (~res.ok) \/
    (/\ SlotRaw(res.tree, "tax") = PriceText(TaxTotal(sc), sc.cur)
     /\ SlotRaw(res.tree, "lm.ext") = PriceText(Subtotal(sc), sc.cur)
     /\ SlotRaw(res.tree, "lm.excl") = PriceText(Subtotal(sc), sc.cur)
     /\ SlotRaw(res.tree, "lm.incl") = PriceText(Total(sc), sc.cur)
     /\ SlotRaw(res.tree, "lm.payable") = PriceText(Total(sc), sc.cur))

LinesMatch(sc, res) ==
  (~res.ok) \/
    (\A k \in 1..Len(sc.lines):
       LET l == sc.lines[k]
           pre == "line" \o NatToStr(k)
       IN /\ SlotRaw(res.tree, pre \o ".ext")
             = PriceText(LineNet(l), sc.cur)
          /\ SlotRaw(res.tree, pre \o ".name") = l.desc
          /\ SlotRaw(res.tree, pre \o ".qty") = QuantityText(l.qty)
          /\ SlotRaw(res.tree, pre \o ".percent") = PercentText(l.bps)
          /\ SlotRaw(res.tree, pre \o ".price")
             = PriceText(l.price, sc.cur))

EscapingSafe(sc, res) ==
  (~res.ok) \/
    (LET p == ParseXml(res.xml)
     IN /\ p.ok
        /\ \A i \in 1..Len(p.leaves): SafeEntityText(p.leaves[i].text)
        /\ \A i \in 1..Len(res.tree):
             SafeEntityText(EscapeXml(res.tree[i].raw)))

DocWellFormed(sc, res) ==
  (~res.ok) \/
    (LET p == ParseXml(res.xml)
     IN /\ p.ok
        /\ StartsWith(res.xml, Decl \o RootOpen)
        /\ EndsWith(res.xml, RootClose)
        /\ Len(p.leaves) = Len(res.tree)
        /\ \A i \in 1..Len(p.leaves):
             p.leaves[i].tag = res.tree[i].tag)

ImplementationOk(sc, res) ==
  /\ res.ok = ImplAccept(sc)
  /\ (~res.ok => res.err = ImplErr(sc))
  /\ TotalsMatch(sc, res)
  /\ LinesMatch(sc, res)
  /\ EscapingSafe(sc, res)
  /\ DocWellFormed(sc, res)

(* ---------------- invariants ---------------- *)

RefusalsTyped ==
  LET sc == CaseAt(idx)
      exp == OracleStatus(sc)
  IN /\ out.ok = (exp = "OK")
     /\ (~out.ok => out.err = exp)

Deterministic == ToUbl(CaseAt(idx), 1) = ToUbl(CaseAt(idx), 2)

OracleAgreement ==
  LET sc == CaseAt(idx)
  IN OracleOk(sc, out) = ImplementationOk(sc, out)

TypeOk ==
  /\ idx \in 1..NCases
  /\ out = ToUbl(CaseAt(idx), 1)
  /\ out.ok \in BOOLEAN
  /\ out.err \in {"", "EmptyInvoice", "MissingNumber", "MissingPartyName",
                  "MissingPartyVat", "MissingPartyCountry", "BadIssueDate"}
  /\ DOMAIN out.tree = 1..Len(out.tree)

Inv ==
  /\ TypeOk
  /\ RefusalsTyped
  /\ Deterministic
  /\ TotalsMatch(CaseAt(idx), out)
  /\ LinesMatch(CaseAt(idx), out)
  /\ EscapingSafe(CaseAt(idx), out)
  /\ DocWellFormed(CaseAt(idx), out)
  (* oracle-load-bearing-clause *)
  /\ OracleAgreement

Init ==
  /\ idx = 1
  /\ out = ToUbl(CaseAt(1), 1)

Next ==
  LET nxt == IF idx < NCases THEN idx + 1 ELSE 1
  IN /\ idx' = nxt
     /\ out' = ToUbl(CaseAt(nxt), 1)

Spec == Init /\ [][Next]_vars
=============================================================================
