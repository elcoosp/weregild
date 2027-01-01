----------------------- MODULE weregild_wire -----------------------
(*
  Executable TLA+ model of the weregild wire round-trip contract (WER-15).

  Modelled from weregild/wire.blood:

    - finite record families: Money, LineItem, Totals, Invoice,
      InvoiceBook, CreditNote, CreditLedger, UsageEvent and AuditEntry;
    - every record has a canonical wire document (an ordered sequence of
      named fields, the abstract form of the fixed-order RFC 8259 JSON);
    - decode(encode(x)) = x exactly for every canonical record in every
      family;
    - a document whose currency differs from the decoder's currency marker
      is refused with WireError.CurrencyMismatch;
    - a document with digits beyond the currency's minor unit is refused
      with decimal.Inexact, never rounded;
    - a document with an unknown/wrong field or a wrong field order is
      refused as Malformed/Bad;
    - an independent canonical oracle, built from its own currency and
      amount-text tables and its own field builders, agrees with the
      implementation decoder on every canonical document and is not an
      identity copy of it.

  Finite abstraction:
    currencies {EUR (2), JPY (0), KWD (3)}, minor amounts {-1, 0, 1, 7},
    texts {"A","B"}, quantities {"1","2.5","3.50"}, vat_bps {0,2000},
    statuses {Draft,Issued,Paid,Void} (credit: Draft,Issued,Void),
    sequences 0..2, line selections of 0..2 lines from two templates,
    zero-or-one journal entries, audit digests from two 64-hex tokens,
    scanned by one deterministic index over all 960 records.

  Mutants flip one flag at a time and must violate Inv:
    DroppedField              encoder drops the last field
    WrongCurrencyAccepted     decoder accepts a mismatched currency
    SubMinorAccepted          decoder rounds sub-minor digits instead of refusing
    ReorderedFields           encoder emits the first two fields swapped
    Asymmetry                 decoder perturbs the reconstructed record
    WrongOracle               the independent oracle is non-identity
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  DroppedField,
  WrongCurrencyAccepted,
  SubMinorAccepted,
  ReorderedFields,
  Asymmetry,
  WrongOracle

Curs == <<"EUR", "JPY", "KWD">>
Amounts == <<-1, 0, 1, 7>>
Texts == <<"A", "B">>
Qtys == <<"1", "2.5">>
UQtys == <<"1", "2.5", "3.50">>
Bps == <<0, 2000>>
InvStatuses == <<"Draft", "Issued", "Paid", "Void">>
CredStatuses == <<"Draft", "Issued", "Void">>
Seqs == <<0, 1, 2>>
Ids == <<"U1", "U2">>
Metrics == <<"requests", "tokens">>
Ats == <<0, 1, 1700000000>>
Digests == <<"0000000000000000000000000000000000000000000000000000000000000000", "1111111111111111111111111111111111111111111111111111111111111111">>
Keys == <<"K1", "K2">>

QtySet == {"1", "2.5", "3.50"}
BpsSet == {0, 2000}
InvStatusSet == {"Draft", "Issued", "Paid", "Void"}
CredStatusSet == {"Draft", "Issued", "Void"}
DigestSet == {"0000000000000000000000000000000000000000000000000000000000000000", "1111111111111111111111111111111111111111111111111111111111111111"}
KeySet == {"K1", "K2"}

Pick(s, k) == s[1 + (k % Len(s))]

L1 == [desc |-> "A", qty |-> "1", minor |-> 0, bps |-> 0]
L2 == [desc |-> "B", qty |-> "2.5", minor |-> 7, bps |-> 2000]
LineSelections == <<
  <<>>,
  <<L1>>,
  <<L2>>,
  <<L1, L1>>,
  <<L1, L2>>,
  <<L2, L1>>,
  <<L2, L2>>
>>
BookLines == << <<>>, <<L1>> >>

Base(t, c) ==
  [tag |-> t, cur |-> c,
   minor |-> 0, minorB |-> 0, minorC |-> 0,
   desc |-> "", qty |-> "1", bps |-> 0,
   number |-> "", invoice_number |-> "", status |-> "",
   lines |-> <<>>, seq |-> 0,
   journal |-> <<>>, credited |-> <<>>,
   id |-> "", metric |-> "", at |-> 0,
   prev |-> "", hash |-> "", payload_hash |-> ""]

JEntry(k, num, invnum, status, lines) ==
  [key |-> k, number |-> num, invoice_number |-> invnum, status |-> status, lines |-> lines]

CLine(invnum, gross, credited) ==
  [invoice_number |-> invnum, gross |-> gross, credited |-> credited]

NMoney == 12
NLine == 96
NTotals == 192
NInvoice == 168
NBook == 144
NCredNote == 252
NCredLedger == 36
NUsage == 36
NAudit == 24

OffMoney == 0
OffLine == 12
OffTotals == 108
OffInvoice == 300
OffBook == 468
OffCredNote == 612
OffCredLedger == 864
OffUsage == 900
OffAudit == 936
TotalStates == 960

ScenarioAt(i) ==
  IF i < OffLine THEN
    LET j == i - OffMoney IN
    [Base("Money", Pick(Curs, j)) EXCEPT !.minor = Pick(Amounts, j \div 3)]
  ELSE IF i < OffTotals THEN
    LET j == i - OffLine IN
    [Base("LineItem", Pick(Curs, j))
      EXCEPT !.desc = Pick(Texts, j \div 3),
              !.qty = Pick(Qtys, j \div 6),
              !.minor = Pick(Amounts, j \div 12),
              !.bps = Pick(Bps, j \div 48)]
  ELSE IF i < OffInvoice THEN
    LET j == i - OffTotals IN
    [Base("Totals", Pick(Curs, j))
      EXCEPT !.minor = Pick(Amounts, j \div 3),
              !.minorB = Pick(Amounts, j \div 12),
              !.minorC = Pick(Amounts, j \div 48)]
  ELSE IF i < OffBook THEN
    LET j == i - OffInvoice IN
    [Base("Invoice", Pick(Curs, j))
      EXCEPT !.status = Pick(InvStatuses, j \div 3),
              !.number = Pick(Texts, j \div 12),
              !.lines = LineSelections[1 + ((j \div 24) % 7)]]
  ELSE IF i < OffCredNote THEN
    LET j == i - OffBook IN
    [Base("Book", Pick(Curs, j))
      EXCEPT !.seq = Pick(Seqs, j \div 3),
              !.number = "A",
              !.status = Pick(<<"Draft", "Issued">>, j \div 9),
              !.lines = BookLines[1 + ((j \div 18) % 2)],
              !.journal = IF ((j \div 36) % 2) = 1
                          THEN <<JEntry(Pick(Keys, j \div 72), "B", "", "Issued", <<>>)>>
                          ELSE <<>>]
  ELSE IF i < OffCredLedger THEN
    LET j == i - OffCredNote IN
    [Base("CreditNote", Pick(Curs, j))
      EXCEPT !.status = Pick(CredStatuses, j \div 3),
              !.number = Pick(Texts, j \div 9),
              !.invoice_number = Pick(Texts, j \div 18),
              !.lines = LineSelections[1 + ((j \div 36) % 7)]]
  ELSE IF i < OffUsage THEN
    LET j == i - OffCredLedger IN
    [Base("CreditLedger", Pick(Curs, j))
      EXCEPT !.seq = Pick(Seqs, j \div 3),
              !.credited = IF ((j \div 9) % 2) = 1 THEN <<CLine("A", 7, 1)>> ELSE <<>>,
              !.journal = IF ((j \div 18) % 2) = 1
                          THEN <<JEntry("K1", "B", "A", "Draft", <<L1>>)>>
                          ELSE <<>>]
  ELSE IF i < OffAudit THEN
    LET j == i - OffUsage IN
    [Base("UsageEvent", "")
      EXCEPT !.id = Pick(Ids, j),
              !.metric = Pick(Metrics, j \div 2),
              !.qty = Pick(UQtys, j \div 4),
              !.at = Pick(Ats, j \div 12)]
  ELSE
    LET j == i - OffAudit IN
    [Base("AuditEntry", "")
      EXCEPT !.seq = Pick(Seqs, j),
              !.prev = Pick(Digests, j \div 3),
              !.hash = Pick(Digests, j \div 6),
              !.payload_hash = Pick(Digests, j \div 12)]

ScenSet == { ScenarioAt(i) : i \in 0..TotalStates - 1 }

ScenOf(fam) == { r \in ScenSet : r.tag = fam }

(* ---------------- implementation: amount text and field builders ------- *)

ImplMU(c) == CASE c = "EUR" -> 2 [] c = "JPY" -> 0 [] c = "KWD" -> 3 [] OTHER -> 0

AmtText(c, m) ==
  CASE c = "EUR" ->
         (CASE m = -1 -> "-0.01" [] m = 0 -> "0.00" [] m = 1 -> "0.01" [] m = 7 -> "0.07" [] OTHER -> "?")
    [] c = "JPY" ->
         (CASE m = -1 -> "-1" [] m = 0 -> "0" [] m = 1 -> "1" [] m = 7 -> "7" [] OTHER -> "?")
    [] c = "KWD" ->
         (CASE m = -1 -> "-0.001" [] m = 0 -> "0.000" [] m = 1 -> "0.001" [] m = 7 -> "0.007" [] OTHER -> "?")
    [] OTHER -> "?"

SubSample(c) ==
  CASE c = "EUR" -> "0.001" [] c = "JPY" -> "0.1" [] c = "KWD" -> "0.0001" [] OTHER -> "0.1"

SubMinorTexts(c) ==
  IF c = "JPY"
  THEN { AmtText(c, m) \o ".1" : m \in {-1, 0, 1, 7} }
  ELSE { AmtText(c, m) \o "1" : m \in {-1, 0, 1, 7} }

F(n, v) == [name |-> n, value |-> v]

EncMoney(cur, m) == <<F("currency", cur), F("amount", AmtText(cur, m))>>

EncLine(cur, l) ==
  <<F("description", l.desc),
    F("quantity", l.qty),
    F("unit_price", EncMoney(cur, l.minor)),
    F("vat_bps", l.bps)>>

EncTotals(cur, a, b, c) ==
  <<F("currency", cur),
    F("subtotal", AmtText(cur, a)),
    F("tax", AmtText(cur, b)),
    F("total", AmtText(cur, c))>>

EncInvoiceDoc(cur, number, status, lines) ==
  <<F("number", number),
    F("status", status),
    F("currency", cur),
    F("lines", [k \in 1..Len(lines) |-> EncLine(cur, lines[k])])>>

EncCreditNoteDoc(cur, number, invnum, status, lines) ==
  <<F("number", number),
    F("invoice_number", invnum),
    F("status", status),
    F("currency", cur),
    F("lines", [k \in 1..Len(lines) |-> EncLine(cur, lines[k])])>>

EncCreditLineDoc(cur, cl) ==
  <<F("invoice_number", cl.invoice_number),
    F("gross", EncMoney(cur, cl.gross)),
    F("credited", EncMoney(cur, cl.credited))>>

EncRaw(rec) ==
  CASE rec.tag = "Money" -> EncMoney(rec.cur, rec.minor)
    [] rec.tag = "LineItem" -> EncLine(rec.cur, [desc |-> rec.desc, qty |-> rec.qty, minor |-> rec.minor, bps |-> rec.bps])
    [] rec.tag = "Totals" -> EncTotals(rec.cur, rec.minor, rec.minorB, rec.minorC)
    [] rec.tag = "Invoice" -> EncInvoiceDoc(rec.cur, rec.number, rec.status, rec.lines)
    [] rec.tag = "Book" ->
       <<F("current", EncInvoiceDoc(rec.cur, rec.number, rec.status, rec.lines)),
         F("seq", rec.seq),
         F("journal", [k \in 1..Len(rec.journal) |->
            <<F("key", rec.journal[k].key),
              F("invoice", EncInvoiceDoc(rec.cur, rec.journal[k].number, rec.journal[k].status, rec.journal[k].lines))>>])>>
    [] rec.tag = "CreditNote" ->
       EncCreditNoteDoc(rec.cur, rec.number, rec.invoice_number, rec.status, rec.lines)
    [] rec.tag = "CreditLedger" ->
       <<F("seq", rec.seq),
         F("credited", [k \in 1..Len(rec.credited) |-> EncCreditLineDoc(rec.cur, rec.credited[k])]),
         F("journal", [k \in 1..Len(rec.journal) |->
            <<F("key", rec.journal[k].key),
              F("note", EncCreditNoteDoc(rec.cur, rec.journal[k].number, rec.journal[k].invoice_number, rec.journal[k].status, rec.journal[k].lines))>>])>>
    [] rec.tag = "UsageEvent" ->
       <<F("id", rec.id), F("metric", rec.metric), F("quantity", rec.qty), F("at", rec.at)>>
    [] rec.tag = "AuditEntry" ->
       <<F("seq", rec.seq), F("prev", rec.prev), F("hash", rec.hash), F("payload_hash", rec.payload_hash)>>
    [] OTHER -> <<>>

SwapFirstTwo(d) ==
  IF Len(d) >= 2 THEN <<d[2], d[1]>> \o SubSeq(d, 3, Len(d)) ELSE d

ImplEncode(rec) ==
  LET d == EncRaw(rec)
  IN IF DroppedField THEN SubSeq(d, 1, Len(d) - 1)
     ELSE IF ReorderedFields THEN SwapFirstTwo(d)
     ELSE d

(* ---------------- implementation decoder ---------------- *)

ParseAmount(cur, text) ==
  IF text = AmtText(cur, -1) THEN [ok |-> TRUE, minor |-> -1, reason |-> "None"]
  ELSE IF text = AmtText(cur, 0) THEN [ok |-> TRUE, minor |-> 0, reason |-> "None"]
  ELSE IF text = AmtText(cur, 1) THEN [ok |-> TRUE, minor |-> 1, reason |-> "None"]
  ELSE IF text = AmtText(cur, 7) THEN [ok |-> TRUE, minor |-> 7, reason |-> "None"]
  ELSE IF text \in SubMinorTexts(cur) THEN
    IF SubMinorAccepted THEN [ok |-> TRUE, minor |-> 0, reason |-> "None"]
    ELSE [ok |-> FALSE, minor |-> 0, reason |-> "Inexact"]
  ELSE [ok |-> FALSE, minor |-> 0, reason |-> "Malformed"]

NamesOk(doc, names) ==
  /\ Len(doc) = Len(names)
  /\ \A i \in 1..Len(names): doc[i].name = names[i]

Reject(tag, cur, reason) == [ok |-> FALSE, rec |-> Base(tag, cur), reason |-> reason]

Perturb(r) ==
  IF r.tag = "UsageEvent" THEN [r EXCEPT !.at = r.at + 1]
  ELSE IF r.tag = "AuditEntry" THEN [r EXCEPT !.seq = r.seq + 1]
  ELSE [r EXCEPT !.minor = r.minor + 1]

Accept(r) ==
  IF Asymmetry THEN [ok |-> TRUE, rec |-> Perturb(r), reason |-> "None"]
  ELSE [ok |-> TRUE, rec |-> r, reason |-> "None"]

DecMoney(cur, doc) ==
  IF ~NamesOk(doc, <<"currency", "amount">>)
  THEN Reject("Money", cur, "Bad")
  ELSE LET dc == doc[1].value
       IN IF dc /= cur /\ ~WrongCurrencyAccepted
          THEN Reject("Money", cur, "CurrencyMismatch")
          ELSE LET p == ParseAmount(cur, doc[2].value)
               IN IF ~p.ok THEN Reject("Money", cur, p.reason)
                  ELSE Accept([Base("Money", dc) EXCEPT !.minor = p.minor])

DecLineRec(cur, doc) ==
  IF ~NamesOk(doc, <<"description", "quantity", "unit_price", "vat_bps">>)
  THEN [ok |-> FALSE, line |-> L1, reason |-> "Bad"]
  ELSE LET p == DecMoney(cur, doc[3].value)
           q == doc[2].value b == doc[4].value
       IN IF ~p.ok THEN [ok |-> FALSE, line |-> L1, reason |-> p.reason]
          ELSE IF q \notin QtySet \/ b \notin BpsSet
          THEN [ok |-> FALSE, line |-> L1, reason |-> "Malformed"]
          ELSE [ok |-> TRUE, line |-> [desc |-> doc[1].value, qty |-> q, minor |-> p.rec.minor, bps |-> b], reason |-> "None"]

DecLines(cur, lines) ==
  LET bad == { k \in 1..Len(lines) : ~DecLineRec(cur, lines[k]).ok }
  IN IF bad /= {}
     THEN [ok |-> FALSE, lines |-> <<>>, reason |-> DecLineRec(cur, lines[CHOOSE k \in bad : TRUE]).reason]
     ELSE [ok |-> TRUE, lines |-> [k \in 1..Len(lines) |-> DecLineRec(cur, lines[k]).line], reason |-> "None"]

DecLineItem(cur, doc) ==
  LET p == DecLineRec(cur, doc)
  IN IF ~p.ok THEN Reject("LineItem", cur, p.reason)
     ELSE Accept([Base("LineItem", cur)
       EXCEPT !.desc = p.line.desc, !.qty = p.line.qty, !.minor = p.line.minor, !.bps = p.line.bps])

DecTotals(cur, doc) ==
  IF ~NamesOk(doc, <<"currency", "subtotal", "tax", "total">>)
  THEN Reject("Totals", cur, "Bad")
  ELSE LET dc == doc[1].value
       IN IF dc /= cur /\ ~WrongCurrencyAccepted
          THEN Reject("Totals", cur, "CurrencyMismatch")
          ELSE LET a == ParseAmount(cur, doc[2].value)
                   b == ParseAmount(cur, doc[3].value)
                   c == ParseAmount(cur, doc[4].value)
               IN IF ~a.ok THEN Reject("Totals", cur, a.reason)
                  ELSE IF ~b.ok THEN Reject("Totals", cur, b.reason)
                  ELSE IF ~c.ok THEN Reject("Totals", cur, c.reason)
                  ELSE Accept([Base("Totals", dc) EXCEPT !.minor = a.minor, !.minorB = b.minor, !.minorC = c.minor])

DecInvoice(cur, doc) ==
  IF ~NamesOk(doc, <<"number", "status", "currency", "lines">>)
  THEN Reject("Invoice", cur, "Bad")
  ELSE LET dc == doc[3].value st == doc[2].value
       IN IF dc /= cur /\ ~WrongCurrencyAccepted
          THEN Reject("Invoice", cur, "CurrencyMismatch")
          ELSE IF st \notin InvStatusSet
          THEN Reject("Invoice", cur, "InvalidStatus")
          ELSE LET ls == DecLines(cur, doc[4].value)
               IN IF ~ls.ok THEN Reject("Invoice", cur, ls.reason)
                  ELSE Accept([Base("Invoice", dc) EXCEPT !.number = doc[1].value, !.status = st, !.lines = ls.lines])

DecBook(cur, doc) ==
  IF ~NamesOk(doc, <<"current", "seq", "journal">>)
  THEN Reject("Book", cur, "Bad")
  ELSE LET ci == DecInvoice(cur, doc[1].value)
           jr == doc[3].value
           badShape == { k \in 1..Len(jr) : ~(NamesOk(jr[k], <<"key", "invoice">>) /\ jr[k][1].value \in KeySet) }
           badInv == { k \in 1..Len(jr) : ~DecInvoice(cur, jr[k][2].value).ok }
       IN IF ~ci.ok THEN Reject("Book", cur, ci.reason)
          ELSE IF badShape /= {}
          THEN Reject("Book", cur, "Bad")
          ELSE IF badInv /= {}
          THEN Reject("Book", cur, DecInvoice(cur, jr[CHOOSE k \in badInv : TRUE][2].value).reason)
          ELSE Accept([Base("Book", ci.rec.cur)
                EXCEPT !.number = ci.rec.number,
                        !.status = ci.rec.status,
                        !.lines = ci.rec.lines,
                        !.seq = doc[2].value,
                        !.journal = [k \in 1..Len(jr) |-> LET iv == DecInvoice(cur, jr[k][2].value).rec
                          IN JEntry(jr[k][1].value, iv.number, "", iv.status, iv.lines)]])

DecCreditNote(cur, doc) ==
  IF ~NamesOk(doc, <<"number", "invoice_number", "status", "currency", "lines">>)
  THEN Reject("CreditNote", cur, "Bad")
  ELSE LET dc == doc[4].value st == doc[3].value
       IN IF dc /= cur /\ ~WrongCurrencyAccepted
          THEN Reject("CreditNote", cur, "CurrencyMismatch")
          ELSE IF st \notin CredStatusSet
          THEN Reject("CreditNote", cur, "InvalidStatus")
          ELSE LET ls == DecLines(cur, doc[5].value)
               IN IF ~ls.ok THEN Reject("CreditNote", cur, ls.reason)
                  ELSE Accept([Base("CreditNote", dc)
                    EXCEPT !.number = doc[1].value,
                            !.invoice_number = doc[2].value,
                            !.status = st,
                            !.lines = ls.lines])

DecCreditLedger(cur, doc) ==
  IF ~NamesOk(doc, <<"seq", "credited", "journal">>)
  THEN Reject("CreditLedger", cur, "Bad")
  ELSE LET cr == doc[2].value jr == doc[3].value
           badCShape == { k \in 1..Len(cr) : ~NamesOk(cr[k], <<"invoice_number", "gross", "credited">>) }
           badMoney == { k \in 1..Len(cr) : ~DecMoney(cur, cr[k][2].value).ok \/ ~DecMoney(cur, cr[k][3].value).ok }
           badJShape == { k \in 1..Len(jr) : ~(NamesOk(jr[k], <<"key", "note">>) /\ jr[k][1].value \in KeySet) }
           badNote == { k \in 1..Len(jr) : ~DecCreditNote(cur, jr[k][2].value).ok }
       IN IF badCShape /= {} THEN Reject("CreditLedger", cur, "Bad")
          ELSE IF badMoney /= {}
          THEN LET k0 == CHOOSE k \in badMoney : TRUE
               IN Reject("CreditLedger", cur,
                    IF ~DecMoney(cur, cr[k0][2].value).ok THEN DecMoney(cur, cr[k0][2].value).reason
                    ELSE DecMoney(cur, cr[k0][3].value).reason)
          ELSE IF badJShape /= {} THEN Reject("CreditLedger", cur, "Bad")
          ELSE IF badNote /= {}
          THEN Reject("CreditLedger", cur, DecCreditNote(cur, jr[CHOOSE k \in badNote : TRUE][2].value).reason)
          ELSE Accept([Base("CreditLedger", cur)
            EXCEPT !.seq = doc[1].value,
                    !.credited = [k \in 1..Len(cr) |->
                      CLine(cr[k][1].value, DecMoney(cur, cr[k][2].value).rec.minor, DecMoney(cur, cr[k][3].value).rec.minor)],
                    !.journal = [k \in 1..Len(jr) |-> LET n == DecCreditNote(cur, jr[k][2].value).rec
                      IN JEntry(jr[k][1].value, n.number, n.invoice_number, n.status, n.lines)]])

DecUsage(doc) ==
  IF ~NamesOk(doc, <<"id", "metric", "quantity", "at">>)
  THEN Reject("UsageEvent", "", "Bad")
  ELSE LET i == doc[1].value m == doc[2].value q == doc[3].value
       IN IF i = "" \/ m = "" THEN Reject("UsageEvent", "", "Malformed")
          ELSE IF q \notin QtySet THEN Reject("UsageEvent", "", "Malformed")
          ELSE Accept([Base("UsageEvent", "") EXCEPT !.id = i, !.metric = m, !.qty = q, !.at = doc[4].value])

DecAudit(doc) ==
  IF ~NamesOk(doc, <<"seq", "prev", "hash", "payload_hash">>)
  THEN Reject("AuditEntry", "", "Bad")
  ELSE IF doc[2].value \notin DigestSet \/ doc[3].value \notin DigestSet \/ doc[4].value \notin DigestSet
  THEN Reject("AuditEntry", "", "Malformed")
  ELSE Accept([Base("AuditEntry", "") EXCEPT !.seq = doc[1].value, !.prev = doc[2].value, !.hash = doc[3].value, !.payload_hash = doc[4].value])

Decode(fam, cur, doc) ==
  CASE fam = "Money" -> DecMoney(cur, doc)
    [] fam = "LineItem" -> DecLineItem(cur, doc)
    [] fam = "Totals" -> DecTotals(cur, doc)
    [] fam = "Invoice" -> DecInvoice(cur, doc)
    [] fam = "Book" -> DecBook(cur, doc)
    [] fam = "CreditNote" -> DecCreditNote(cur, doc)
    [] fam = "CreditLedger" -> DecCreditLedger(cur, doc)
    [] fam = "UsageEvent" -> DecUsage(doc)
    [] fam = "AuditEntry" -> DecAudit(doc)
    [] OTHER -> Reject(fam, cur, "Bad")

(* ---------------- independent canonical oracle ---------------- *)

HasCurrency(fam) ==
  fam \in {"Money", "LineItem", "Totals", "Invoice", "Book", "CreditNote", "CreditLedger"}



OField(n, v) == [name |-> n, value |-> v]

OracleMU(c) ==
  IF c = "EUR" THEN 2 ELSE IF c = "JPY" THEN 0 ELSE IF c = "KWD" THEN 3 ELSE 0

OracleAmtText(c, m) ==
  LET row == IF c = "EUR" THEN <<"-0.01", "0.00", "0.01", "0.07">>
             ELSE IF c = "JPY" THEN <<"-1", "0", "1", "7">>
             ELSE <<"-0.001", "0.000", "0.001", "0.007">>
      k == IF m = -1 THEN 1 ELSE IF m = 0 THEN 2 ELSE IF m = 1 THEN 3 ELSE 4
  IN row[k]

OEncMoney(c, m) == <<OField("currency", c), OField("amount", OracleAmtText(c, m))>>

OEncLine(c, l) ==
  <<OField("description", l.desc),
    OField("quantity", l.qty),
    OField("unit_price", OEncMoney(c, l.minor)),
    OField("vat_bps", l.bps)>>

OEncInvoice(c, number, status, lines) ==
  <<OField("number", number),
    OField("status", status),
    OField("currency", c),
    OField("lines", [k \in 1..Len(lines) |-> OEncLine(c, lines[k])])>>

OEncCreditNote(c, number, invnum, status, lines) ==
  <<OField("number", number),
    OField("invoice_number", invnum),
    OField("status", status),
    OField("currency", c),
    OField("lines", [k \in 1..Len(lines) |-> OEncLine(c, lines[k])])>>

OracleEncode(r) ==
  IF r.tag = "Money" THEN OEncMoney(r.cur, r.minor)
  ELSE IF r.tag = "LineItem" THEN OEncLine(r.cur, [desc |-> r.desc, qty |-> r.qty, minor |-> r.minor, bps |-> r.bps])
  ELSE IF r.tag = "Totals" THEN
    <<OField("currency", r.cur),
      OField("subtotal", OracleAmtText(r.cur, r.minor)),
      OField("tax", OracleAmtText(r.cur, r.minorB)),
      OField("total", OracleAmtText(r.cur, r.minorC))>>
  ELSE IF r.tag = "Invoice" THEN OEncInvoice(r.cur, r.number, r.status, r.lines)
  ELSE IF r.tag = "Book" THEN
    <<OField("current", OEncInvoice(r.cur, r.number, r.status, r.lines)),
      OField("seq", r.seq),
      OField("journal", [k \in 1..Len(r.journal) |->
        <<OField("key", r.journal[k].key),
          OField("invoice", OEncInvoice(r.cur, r.journal[k].number, r.journal[k].status, r.journal[k].lines))>>])>>
  ELSE IF r.tag = "CreditNote" THEN OEncCreditNote(r.cur, r.number, r.invoice_number, r.status, r.lines)
  ELSE IF r.tag = "CreditLedger" THEN
    <<OField("seq", r.seq),
      OField("credited", [k \in 1..Len(r.credited) |->
        <<OField("invoice_number", r.credited[k].invoice_number),
          OField("gross", OEncMoney(r.cur, r.credited[k].gross)),
          OField("credited", OEncMoney(r.cur, r.credited[k].credited))>>]),
      OField("journal", [k \in 1..Len(r.journal) |->
        <<OField("key", r.journal[k].key),
          OField("note", OEncCreditNote(r.cur, r.journal[k].number, r.journal[k].invoice_number, r.journal[k].status, r.journal[k].lines))>>])>>
  ELSE IF r.tag = "UsageEvent" THEN
    <<OField("id", r.id), OField("metric", r.metric), OField("quantity", r.qty), OField("at", r.at)>>
  ELSE IF r.tag = "AuditEntry" THEN
    <<OField("seq", r.seq), OField("prev", r.prev), OField("hash", r.hash), OField("payload_hash", r.payload_hash)>>
  ELSE <<>>

OracleDecode(fam, cur, doc) ==
  IF WrongOracle THEN [ok |-> FALSE, rec |-> Base(fam, cur), reason |-> "WrongOracle"]
  ELSE LET cands == { y \in ScenOf(fam) : OracleEncode(y) = doc /\ (~HasCurrency(fam) \/ y.cur = cur) }
       IN IF Cardinality(cands) = 1
          THEN [ok |-> TRUE, rec |-> CHOOSE y \in cands : TRUE, reason |-> "None"]
          ELSE [ok |-> FALSE, rec |-> Base(fam, cur), reason |-> "Bad"]

(* ---------------- state ---------------- *)

VARIABLES
  idx,
  curR

vars == <<idx, curR>>

TypeOk ==
  /\ idx \in 0..TotalStates - 1
  /\ curR \in ScenSet

Init ==
  /\ idx = 0
  /\ curR = ScenarioAt(0)

Next ==
  /\ idx' = (idx + 1) % TotalStates
  /\ curR' = ScenarioAt((idx + 1) % TotalStates)

Spec == Init /\ [][Next]_vars

(* ---------------- invariants ---------------- *)

OtherCur(c) == IF c = "EUR" THEN "JPY" ELSE "EUR"

Roundtrip ==
  LET d == Decode(curR.tag, curR.cur, ImplEncode(curR))
  IN d.ok /\ d.rec = curR

CurrencyMismatchRejected ==
  ~HasCurrency(curR.tag) \/
  (curR.tag = "CreditLedger" /\ Len(curR.credited) = 0 /\ Len(curR.journal) = 0) \/
  LET d == Decode(curR.tag, OtherCur(curR.cur), ImplEncode(curR))
  IN ~d.ok /\ d.reason = "CurrencyMismatch"

SetFVals(doc, i, v) ==
  [k \in 1..Len(doc) |-> IF k = i THEN [name |-> doc[k].name, value |-> v] ELSE doc[k]]

SubMoney(doc, cur) == SetFVals(doc, 2, SubSample(cur))

SubLine(doc, cur) == SetFVals(doc, 3, SubMoney(doc[3].value, cur))

SubInvoice(doc, cur) ==
  IF Len(doc[4].value) > 0
  THEN SetFVals(doc, 4, [k \in 1..Len(doc[4].value) |->
    IF k = 1 THEN SubLine(doc[4].value[1], cur) ELSE doc[4].value[k]])
  ELSE <<>>

SubCreditNote(doc, cur) ==
  IF Len(doc[5].value) > 0
  THEN SetFVals(doc, 5, [k \in 1..Len(doc[5].value) |->
    IF k = 1 THEN SubLine(doc[5].value[1], cur) ELSE doc[5].value[k]])
  ELSE <<>>

SubMinorDoc(r) ==
  IF r.tag = "Money" THEN SubMoney(EncRaw(r), r.cur)
  ELSE IF r.tag = "LineItem" THEN SubLine(EncRaw(r), r.cur)
  ELSE IF r.tag = "Totals" THEN SetFVals(EncRaw(r), 2, SubSample(r.cur))
  ELSE IF r.tag = "Invoice" THEN SubInvoice(EncRaw(r), r.cur)
  ELSE IF r.tag = "CreditNote" THEN SubCreditNote(EncRaw(r), r.cur)
  ELSE IF r.tag = "Book" THEN
    LET doc == EncRaw(r)
        sInv == SubInvoice(doc[1].value, r.cur)
    IN IF sInv /= <<>> THEN SetFVals(doc, 1, sInv)
       ELSE LET jr == doc[3].value
            IN IF Len(jr) > 0
               THEN LET jdoc == jr[1] s2 == SubInvoice(jdoc[2].value, r.cur)
                    IN IF s2 /= <<>>
                       THEN SetFVals(doc, 3, [k \in 1..Len(jr) |->
                         IF k = 1 THEN SetFVals(jdoc, 2, s2) ELSE jr[k]])
                       ELSE <<>>
               ELSE <<>>
  ELSE IF r.tag = "CreditLedger" THEN
    LET doc == EncRaw(r) cr == doc[2].value jr == doc[3].value
    IN IF Len(cr) > 0
       THEN LET e == cr[1]
            IN SetFVals(doc, 2, [k \in 1..Len(cr) |->
                 IF k = 1 THEN SetFVals(e, 2, SubMoney(e[2].value, r.cur)) ELSE cr[k]])
       ELSE IF Len(jr) > 0
       THEN LET j == jr[1] note == j[2].value
            IN IF Len(note[5].value) > 0
               THEN LET sNote == SetFVals(note, 5, [k \in 1..Len(note[5].value) |->
                      IF k = 1 THEN SubLine(note[5].value[1], r.cur) ELSE note[5].value[k]])
                    IN SetFVals(doc, 3, [k \in 1..Len(jr) |->
                         IF k = 1 THEN SetFVals(j, 2, sNote) ELSE jr[k]])
               ELSE <<>>
       ELSE <<>>
  ELSE <<>>

SubMinorRejected ==
  LET sub == SubMinorDoc(curR)
  IN sub = <<>> \/
     (LET d == Decode(curR.tag, curR.cur, sub)
      IN ~d.ok /\ d.reason = "Inexact")

BadFieldDoc(r) ==
  LET doc == EncRaw(r)
  IN [k \in 1..Len(doc) |->
        IF k = 1 THEN [name |-> "bogus", value |-> doc[k].value] ELSE doc[k]]

WrongFieldRejected ==
  LET d == Decode(curR.tag, curR.cur, BadFieldDoc(curR))
  IN ~d.ok /\ d.reason = "Bad"

OracleAgreement ==
  LET doc == ImplEncode(curR)
      d == Decode(curR.tag, curR.cur, doc)
      o == OracleDecode(curR.tag, curR.cur, doc)
  IN d.ok = o.ok /\ (d.ok => d.rec = o.rec)

Inv ==
  /\ TypeOk
  /\ Roundtrip
  /\ CurrencyMismatchRejected
  /\ SubMinorRejected
  /\ WrongFieldRejected
  /\ OracleAgreement
=============================================================================
