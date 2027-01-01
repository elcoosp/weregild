----------------------- MODULE weregild_pdf -----------------------
(*
  Protocol-level TLA+ model of weregild's PDF 1.7 emitter and its
  independent validator oracle (WER-16).

  Modelled from weregild.pdf.build_pages, weregild.pdf.render_invoice and
  weregild.pdf.layout_invoice:

    - a finite invoice scenario is a row count in
      {0, 1, 5, 31, 32, 33, 64, 65} and one of five amount shapes
      (positive EUR, negative EUR, zero EUR, JPY, KWD);
    - the layout emits body(rows) = 1 when rows = 0 else ceil(rows / 32)
      pages; page p carries its rows, the "Page p of M" label, and the
      final page carries the exact Subtotal: / Tax: / Total: lines;
    - the PDF object layout is one Catalog (1), one Pages (2), for each
      page p a Page object (2p+1) and a Contents stream (2p+2), and one
      shared Helvetica Font object (3 + 2*body) whose /Count, /Kids,
      /Contents references and /Length entries are exact;
    - byte offsets are accumulated in object order: header prefix length
      plus the lengths of the preceding "id 0 obj ... endobj" blocks;
      the xref table records entry 0 (free) and one entry per object,
      startxref and the trailer /Size carry the xref offset and object
      count, and the document ends with %%EOF.

  Independent validator oracle (never calls the emitter accumulators):
    OracleWalk recomputes each object offset from the emitted object bodies
    with its own block-length arithmetic and checks the written xref
    entries, count, startxref and trailer pointer against that walk.
    OracleHeaderOk splits the header at its first newline and compares the
    first line; OracleFooterOk splits the footer into lines and checks the
    last line. OraclePagesOk parses the declared /Count and /Kids list out
    of the emitted Pages body and checks they agree with the emitted page
    objects. OracleTotalsOk scans the extracted lines for the prefixes and
    compares the parsed suffixes with the shape amounts. WrongOracle* flags
    perturb each oracle leg (xref, header, footer, pages, totals) so the
    mutants prove OracleAgreement is not an identity copy of the
    implementation predicates.

  Main config checks:
    TypeOk                   : state domains and document shape
    ObjectLayoutOk           : object count 3 + 2*pages, fixed object order
                               and sequential object ids
    HeaderOk                 : the emitted document starts with %PDF-1.7
    FooterOk                 : the emitted document ends with %%EOF
    TrailerSizeOk            : trailer /Size equals object count + 1
    XrefCountOk              : k+1 xref entries with the free entry first
    XrefEntryMatchesActual   : every written xref offset equals its object's
                               actual byte offset in the emitted layout
    XrefPointerMatchesActual : startxref and xrefOffset equal the actual xref
                               table offset
    XrefSpansObjects         : offsets are strictly increasing and inside
                               [0, xrefOffset)
    ActualPagesOk            : emitted Page objects = ceil(rows/32) min 1
    PagesCountOk             : emitted Pages /Count equals the page count
    KidsOk                   : emitted /Kids lists every page object in order
    ContentsRefsOk           : each Page /Contents points to its content object
    ContentLengthsOk         : each Contents /Length equals its stream length
    PageLabelsPresent        : every page carries its "Page p of M" label
    TotalsPresent            : Subtotal: / Tax: / Total: lines are present
                               with the exact shape amounts
    Deterministic            : two renders of the same input are identical
    OracleAgreement          : the independent oracle report equals the
                               implementation report predicate by predicate

  Mutants flip one flag at a time and must fail:
    WrongHeader                : header is %PDF-1.6 instead of %PDF-1.7
    MissingEof                 : the trailing %%EOF is missing
    WrongXrefOffset            : xref entries are all one byte too high
    MissingTotals              : the totals block is omitted
    NonDeterministicTimestamp  : a /CreationDate differs between renders
    WrongOracleXref            : oracle xref offsets are off by one
    WrongOracleHeader          : oracle expects %PDF-1.6
    WrongOracleFooter          : oracle expects a different last line
    WrongOraclePages           : oracle expects /Count = page count + 1
    WrongOracleTotals          : oracle expects a different subtotal/tax/total
    PageCountOff               : emitted /Count is page count + 1
    DropKid                    : emitted /Kids drops the first page object
    WrongContentsRef           : a Page /Contents points to the wrong object
    WrongContentLength         : a Contents /Length is one byte too high
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  WrongHeader,
  MissingEof,
  WrongXrefOffset,
  MissingTotals,
  NonDeterministicTimestamp,
  WrongOracleXref,
  WrongOracleHeader,
  WrongOracleFooter,
  WrongOraclePages,
  WrongOracleTotals,
  PageCountOff,
  DropKid,
  WrongContentsRef,
  WrongContentLength

VARIABLES
  idx,
  pdf

vars == <<idx, pdf>>

RowsDomain == <<0, 1, 5, 31, 32, 33, 64, 65>>

Shapes ==
  << [sub |-> "100.00", tax |-> "20.00", tot |-> "120.00", cur |-> "EUR"],
     [sub |-> "-100.00", tax |-> "-20.00", tot |-> "-120.00", cur |-> "EUR"],
     [sub |-> "0.00", tax |-> "0.00", tot |-> "0.00", cur |-> "EUR"],
     [sub |-> "1000", tax |-> "100", tot |-> "1100", cur |-> "JPY"],
     [sub |-> "12.345", tax |-> "0.617", tot |-> "12.962", cur |-> "KWD"] >>

NRows == Len(RowsDomain)
NShapes == Len(Shapes)
NCases == NRows * NShapes

CaseAt(i) ==
  [ rows |-> RowsDomain[((i - 1) \div NShapes) + 1],
    shape |-> Shapes[((i - 1) % NShapes) + 1] ]

ROWS_PER_PAGE == 32

PagesOf(rows) ==
  IF rows = 0 THEN 1 ELSE (rows - 1) \div ROWS_PER_PAGE + 1

ExpectedPages(rows) ==
  IF rows = 0 THEN 1 ELSE (rows - 1) \div ROWS_PER_PAGE + 1

RowsOnPage(rows, p) ==
  IF rows = 0
  THEN 0
  ELSE IF p < PagesOf(rows)
       THEN ROWS_PER_PAGE
       ELSE rows - (PagesOf(rows) - 1) * ROWS_PER_PAGE

HeaderText == IF WrongHeader THEN "%PDF-1.6\n" ELSE "%PDF-1.7\n"

ExpectedHeader == "%PDF-1.7\n"

(* ---------------- tiny string helpers ---------------- *)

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

RECURSIVE FindFrom(_, _, _)
FindFrom(s, sub, i) ==
  IF i + Len(sub) - 1 > Len(s)
  THEN 0
  ELSE IF SubSeq(s, i, i + Len(sub) - 1) = sub
       THEN i
       ELSE FindFrom(s, sub, i + 1)

Find(s, sub) == FindFrom(s, sub, 1)

TailFrom(s, i) == IF i > Len(s) THEN "" ELSE SubSeq(s, i, Len(s))

StartsWith(s, pre) ==
  Len(s) >= Len(pre) /\ SubSeq(s, 1, Len(pre)) = pre

EndsWith(s, suf) ==
  Len(s) >= Len(suf) /\ SubSeq(s, Len(s) - Len(suf) + 1, Len(s)) = suf

FirstLine(s) ==
  LET i == Find(s, "\n") IN
  IF i = 0 THEN s ELSE SubSeq(s, 1, i - 1)

RECURSIVE SplitLinesRec(_, _, _, _)
SplitLinesRec(s, i, start, acc) ==
  IF i > Len(s)
  THEN Append(acc, IF start > Len(s) THEN "" ELSE SubSeq(s, start, Len(s)))
  ELSE IF SubSeq(s, i, i) = "\n"
       THEN SplitLinesRec(s, i + 1, i + 1,
              Append(acc,
                     IF start > i - 1 THEN ""
                     ELSE SubSeq(s, start, i - 1)))
       ELSE SplitLinesRec(s, i + 1, start, acc)

SplitLines(s) == SplitLinesRec(s, 1, 1, <<>>)

LastLine(s) == LET ls == SplitLines(s) IN ls[Len(ls)]

DigitSet == {"0", "1", "2", "3", "4", "5", "6", "7", "8", "9"}

DigitVal(c) ==
  CASE c = "0" -> 0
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

RECURSIVE ParseDigitsRec(_, _, _)
ParseDigitsRec(s, i, acc) ==
  IF i > Len(s)
  THEN acc
  ELSE IF SubSeq(s, i, i) \in DigitSet
       THEN ParseDigitsRec(s, i + 1,
                           acc * 10 + DigitVal(SubSeq(s, i, i)))
       ELSE acc

ParseNatAt(s, i) == ParseDigitsRec(s, i, 0)

PrefixNat(s, pre) ==
  LET i == Find(s, pre) IN
  IF i = 0 THEN 0 ELSE ParseNatAt(s, i + Len(pre))

RECURSIVE ScanKidsRec(_, _, _, _)
ScanKidsRec(s, i, cur, acc) ==
  IF i > Len(s)
  THEN IF cur > 0 THEN Append(acc, cur) ELSE acc
  ELSE IF SubSeq(s, i, i) = "]"
       THEN IF cur > 0 THEN Append(acc, cur) ELSE acc
       ELSE IF SubSeq(s, i, i) \in DigitSet
            THEN ScanKidsRec(s, i + 1,
                             cur * 10 + DigitVal(SubSeq(s, i, i)), acc)
            ELSE IF cur > 0
                 THEN ScanKidsRec(s, i + 1, 0, Append(acc, cur))
                 ELSE ScanKidsRec(s, i + 1, 0, acc)

KidsList(body) ==
  LET i == Find(body, "/Kids [") IN
  IF i = 0 THEN <<>> ELSE ScanKidsRec(body, i + 7, 0, <<>>)

StreamLen(body) ==
  LET a == Find(body, "stream\n")
      b == Find(body, "endstream")
  IN IF a = 0 \/ b = 0 THEN -1 ELSE b - (a + 7)

RECURSIVE Repeat(_, _)
Repeat(s, n) ==
  IF n <= 0 THEN "" ELSE s \o Repeat(s, n - 1)

RECURSIVE AppendRowLines(_, _)
AppendRowLines(acc, n) ==
  IF n <= 0 THEN acc ELSE AppendRowLines(Append(acc, "Row line"), n - 1)

RECURSIVE PageLinesRec(_, _, _, _, _)
PageLinesRec(rows, shape, p, pages, acc) ==
  IF p > pages
  THEN acc
  ELSE LET a1 == AppendRowLines(acc, RowsOnPage(rows, p))
           a2 == Append(a1,
                        "Page " \o NatToStr(p) \o " of " \o NatToStr(pages))
           a3 == IF p = pages /\ ~MissingTotals
                 THEN Append(Append(Append(a2, "Subtotal: " \o shape.sub),
                                    "Tax: " \o shape.tax),
                             "Total: " \o shape.tot)
                 ELSE a2
       IN PageLinesRec(rows, shape, p + 1, pages, a3)

TextLines(rows, shape) ==
  PageLinesRec(rows, shape, 1, PagesOf(rows), <<>>)

(* ---------------- implementation: content streams and objects -------- *)

RowText == "BT /F1 12 Tf 50 780 Td (Row line) Tj ET\n"

ContentOfPage(rows, shape, p) ==
  LET pages == PagesOf(rows)
      rowsPart == Repeat(RowText, RowsOnPage(rows, p))
      label == "BT /F1 12 Tf 50 40 Td (Page " \o NatToStr(p)
               \o " of " \o NatToStr(pages) \o ") Tj ET\n"
      totals == IF p = pages /\ ~MissingTotals
                THEN "BT /F1 12 Tf 400 100 Td (Subtotal: " \o shape.sub \o ") Tj ET\n"
                     \o "BT /F1 12 Tf 400 84 Td (Tax: " \o shape.tax \o ") Tj ET\n"
                     \o "BT /F1 12 Tf 400 68 Td (Total: " \o shape.tot \o ") Tj ET\n"
                ELSE ""
  IN rowsPart \o label \o totals

CatalogBody == "<< /Type /Catalog /Pages 2 0 R >>"

FontBody == "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"

RECURSIVE KidsRec(_, _)
KidsRec(pages, i) ==
  IF i > pages
  THEN ""
  ELSE IF DropKid /\ i = 1
       THEN KidsRec(pages, i + 1)
       ELSE (IF i = 1 THEN "" ELSE " ") \o NatToStr(3 + 2 * (i - 1))
            \o " 0 R" \o KidsRec(pages, i + 1)

PagesBody(pages) ==
  "<< /Type /Pages /Kids [" \o KidsRec(pages, 1) \o "] /Count "
  \o NatToStr(pages + (IF PageCountOff THEN 1 ELSE 0)) \o " >>"

PageBody(p, pages) ==
  "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 "
  \o NatToStr(3 + 2 * pages) \o " 0 R >> >> /Contents "
  \o NatToStr(4 + 2 * (p - 1) + (IF WrongContentsRef THEN 1 ELSE 0))
  \o " 0 R >>"

ContentBody(content) ==
  "<< /Length " \o NatToStr(Len(content) + (IF WrongContentLength THEN 1 ELSE 0))
  \o " >>\nstream\n" \o content \o "endstream"

RECURSIVE PageObjs(_, _, _, _)
PageObjs(rows, shape, p, pages) ==
  IF p > pages
  THEN <<>>
  ELSE << [kind |-> "page", body |-> PageBody(p, pages)],
          [kind |-> "content",
           body |-> ContentBody(ContentOfPage(rows, shape, p))] >>
       \o PageObjs(rows, shape, p + 1, pages)

RawObjects(rows, shape) ==
  << [kind |-> "catalog", body |-> CatalogBody],
     [kind |-> "pages", body |-> PagesBody(PagesOf(rows))] >>
  \o PageObjs(rows, shape, 1, PagesOf(rows))
  \o << [kind |-> "font", body |-> FontBody] >>

WithIds(raw) ==
  [i \in 1..Len(raw) |->
     [id |-> i, kind |-> raw[i].kind, body |-> raw[i].body]]

FileObjects(rows, shape) == WithIds(RawObjects(rows, shape))

ObjBlock(o) ==
  NatToStr(o.id) \o " 0 obj\n" \o o.body \o "\nendobj\n"

RECURSIVE ScanOffsets(_, _, _)
ScanOffsets(objs, i, acc) ==
  IF i > Len(objs)
  THEN <<>>
  ELSE <<acc>> \o ScanOffsets(objs, i + 1, acc + Len(ObjBlock(objs[i])))

TrueOffsets(objs) == ScanOffsets(objs, 1, Len(HeaderText))

RECURSIVE SumBlockLens(_, _, _)
SumBlockLens(objs, i, acc) ==
  IF i > Len(objs)
  THEN acc
  ELSE SumBlockLens(objs, i + 1, acc + Len(ObjBlock(objs[i])))

TrueXrefOffset(objs) == Len(HeaderText) + SumBlockLens(objs, 1, 0)

RECURSIVE EmitXref(_, _, _, _)
EmitXref(objs, i, acc, entries) ==
  IF i > Len(objs)
  THEN [entries |-> entries, end |-> acc]
  ELSE EmitXref(objs, i + 1, acc + Len(ObjBlock(objs[i])),
                Append(entries,
                       [num |-> i,
                        off |-> acc + (IF WrongXrefOffset THEN 1 ELSE 0)]))

Emit(rows, shape, call) ==
  LET objs == FileObjects(rows, shape)
      walk == EmitXref(objs, 1, Len(HeaderText),
                       <<[num |-> 0, off |-> 0]>>)
      xo == walk.end
      stamp == IF NonDeterministicTimestamp
               THEN " /CreationDate (T" \o NatToStr(call) \o ")"
               ELSE ""
      trailer == "trailer\n<< /Size " \o NatToStr(Len(objs) + 1)
                 \o " /Root 1 0 R" \o stamp \o " >>"
      footer == "startxref\n" \o NatToStr(xo) \o "\n"
                \o (IF MissingEof THEN "" ELSE "%%EOF")
  IN [ rows |-> rows,
       shape |-> shape,
       header |-> HeaderText,
       objects |-> objs,
       xref |-> walk.entries,
       xrefOffset |-> xo,
       startxref |-> xo,
       trailer |-> trailer,
       footer |-> footer,
       lines |-> TextLines(rows, shape),
       timestamp |-> stamp ]

(* ---------------- independent validator oracle ---------------- *)

RECURSIVE OracleWalk(_, _, _, _)
OracleWalk(objs, i, acc, outs) ==
  IF i > Len(objs)
  THEN [offs |-> outs, end |-> acc]
  ELSE LET step == Len(NatToStr(objs[i].id)) + 7 + Len(objs[i].body) + 8
           written == acc + (IF WrongOracleXref THEN 1 ELSE 0)
       IN OracleWalk(objs, i + 1, acc + step, Append(outs, written))

OracleXrefOk(d) ==
  LET r == OracleWalk(d.objects, 1, Len(ExpectedHeader), <<>>)
  IN /\ Len(d.xref) = Len(d.objects) + 1
     /\ d.xref[1].num = 0
     /\ d.xref[1].off = 0
     /\ \A i \in 1..Len(d.objects):
          /\ d.xref[i + 1].num = i
          /\ d.xref[i + 1].off = r.offs[i]
     /\ d.startxref = r.end
     /\ d.xrefOffset = r.end
     /\ PrefixNat(d.trailer, "/Size ") = Len(d.objects) + 1

OracleHeaderOk(d) ==
  FirstLine(d.header)
  = (IF WrongOracleHeader THEN "%PDF-1.6" ELSE "%PDF-1.7")

OracleFooterOk(d) ==
  LastLine(d.footer)
  = (IF WrongOracleFooter THEN "%%END" ELSE "%%EOF")

OraclePagesOk(d) ==
  LET declared == PrefixNat(d.objects[2].body, "/Count ")
      actual == Cardinality({i \in 1..Len(d.objects):
                              d.objects[i].kind = "page"})
      kids == Len(KidsList(d.objects[2].body))
  IN /\ declared = actual + (IF WrongOraclePages THEN 1 ELSE 0)
     /\ kids = actual

OracleTotalsOk(d) ==
  LET esub == IF WrongOracleTotals THEN "999.99" ELSE d.shape.sub
      etax == IF WrongOracleTotals THEN "999.99" ELSE d.shape.tax
      etot == IF WrongOracleTotals THEN "999.99" ELSE d.shape.tot
  IN /\ \E i \in 1..Len(d.lines):
          StartsWith(d.lines[i], "Subtotal: ")
          /\ TailFrom(d.lines[i], 11) = esub
     /\ \E i \in 1..Len(d.lines):
          StartsWith(d.lines[i], "Tax: ")
          /\ TailFrom(d.lines[i], 6) = etax
     /\ \E i \in 1..Len(d.lines):
          StartsWith(d.lines[i], "Total: ")
          /\ TailFrom(d.lines[i], 8) = etot

(* ---------------- implementation predicates and invariants ------- *)

LineSet == {pdf.lines[i] : i \in 1..Len(pdf.lines)}

HeaderOk == pdf.header = "%PDF-1.7\n"

FooterOk == EndsWith(pdf.footer, "%%EOF")

TrailerSizeOk == PrefixNat(pdf.trailer, "/Size ") = Len(pdf.objects) + 1

ObjectLayoutOk ==
  LET objs == pdf.objects
      n == Len(objs)
      pages == ExpectedPages(pdf.rows)
  IN /\ n = 3 + 2 * pages
     /\ objs[1].kind = "catalog"
     /\ objs[2].kind = "pages"
     /\ objs[n].kind = "font"
     /\ \A k \in 1..pages:
          /\ objs[2 * k + 1].kind = "page"
          /\ objs[2 * k + 2].kind = "content"
     /\ \A i \in 1..n: objs[i].id = i

XrefCountOk ==
  /\ Len(pdf.xref) = Len(pdf.objects) + 1
  /\ pdf.xref[1].num = 0
  /\ pdf.xref[1].off = 0

XrefEntryMatchesActual ==
  LET trueOffs == TrueOffsets(pdf.objects)
  IN \A i \in 1..Len(pdf.objects):
       /\ pdf.xref[i + 1].num = i
       /\ pdf.xref[i + 1].off = trueOffs[i]

XrefPointerMatchesActual ==
  /\ pdf.startxref = TrueXrefOffset(pdf.objects)
  /\ pdf.xrefOffset = TrueXrefOffset(pdf.objects)

XrefSpansObjects ==
  LET xo == TrueXrefOffset(pdf.objects)
      offs == TrueOffsets(pdf.objects)
  IN /\ \A i \in 1..Len(pdf.objects):
         0 <= offs[i] /\ offs[i] < xo
     /\ \A i \in 1..Len(pdf.objects) - 1:
          offs[i] < offs[i + 1]

XrefWellFormed ==
  /\ XrefCountOk
  /\ XrefEntryMatchesActual
  /\ XrefPointerMatchesActual
  /\ XrefSpansObjects

ActualPagesOk ==
  Cardinality({i \in 1..Len(pdf.objects): pdf.objects[i].kind = "page"})
  = ExpectedPages(pdf.rows)

PagesCountOk ==
  PrefixNat(pdf.objects[2].body, "/Count ") = ExpectedPages(pdf.rows)

KidsOk ==
  KidsList(pdf.objects[2].body)
  = [k \in 1..ExpectedPages(pdf.rows) |-> 3 + 2 * (k - 1)]

ContentsRefsOk ==
  \A k \in 1..ExpectedPages(pdf.rows):
    LET pageObj == pdf.objects[2 * k + 1]
        cid == 4 + 2 * (k - 1)
    IN /\ pageObj.kind = "page"
       /\ PrefixNat(pageObj.body, "/Contents ") = cid
       /\ pdf.objects[cid].kind = "content"
       /\ pdf.objects[cid].id = cid

ContentLengthsOk ==
  \A i \in 1..Len(pdf.objects):
    pdf.objects[i].kind = "content"
    => PrefixNat(pdf.objects[i].body, "/Length ")
       = StreamLen(pdf.objects[i].body)

PagesStructureOk ==
  /\ ActualPagesOk
  /\ PagesCountOk
  /\ KidsOk
  /\ ContentsRefsOk
  /\ ContentLengthsOk

PageLabelsPresent ==
  \A p \in 1..ExpectedPages(pdf.rows):
    ("Page " \o NatToStr(p) \o " of " \o NatToStr(ExpectedPages(pdf.rows)))
    \in LineSet

TotalsPresent ==
  /\ ("Subtotal: " \o pdf.shape.sub) \in LineSet
  /\ ("Tax: " \o pdf.shape.tax) \in LineSet
  /\ ("Total: " \o pdf.shape.tot) \in LineSet

Deterministic == Emit(pdf.rows, pdf.shape, 1) = Emit(pdf.rows, pdf.shape, 2)

OracleAgreement ==
  /\ OracleHeaderOk(pdf) = HeaderOk
  /\ OracleFooterOk(pdf) = FooterOk
  /\ OracleXrefOk(pdf) = XrefWellFormed
  /\ OraclePagesOk(pdf) = PagesStructureOk
  /\ OracleTotalsOk(pdf) = TotalsPresent

TypeOk ==
  /\ idx \in 1..NCases
  /\ pdf.rows \in {RowsDomain[i] : i \in 1..NRows}
  /\ pdf.shape \in {Shapes[i] : i \in 1..NShapes}
  /\ pdf.header \in {"%PDF-1.6\n", "%PDF-1.7\n"}
  /\ DOMAIN pdf.objects = 1..Len(pdf.objects)
  /\ Len(pdf.objects) >= 5
  /\ DOMAIN pdf.xref = 1..Len(pdf.xref)
  /\ pdf.xrefOffset \in 0..TrueXrefOffset(pdf.objects)
  /\ pdf.startxref \in 0..TrueXrefOffset(pdf.objects)
  /\ pdf.timestamp \in {"", " /CreationDate (T1)", " /CreationDate (T2)"}

Inv ==
  /\ TypeOk
  /\ ObjectLayoutOk
  /\ HeaderOk
  /\ FooterOk
  /\ TrailerSizeOk
  /\ XrefCountOk
  /\ XrefEntryMatchesActual
  /\ XrefPointerMatchesActual
  /\ XrefSpansObjects
  /\ ActualPagesOk
  /\ PagesCountOk
  /\ KidsOk
  /\ ContentsRefsOk
  /\ ContentLengthsOk
  /\ PageLabelsPresent
  /\ TotalsPresent
  /\ Deterministic
  /\ OracleAgreement

Init ==
  LET sc == CaseAt(1)
  IN /\ idx = 1
     /\ pdf = Emit(sc.rows, sc.shape, 1)

Next ==
  LET nxt == IF idx < NCases THEN idx + 1 ELSE 1
      sc == CaseAt(nxt)
  IN /\ idx' = nxt
     /\ pdf' = Emit(sc.rows, sc.shape, 1)

Spec == Init /\ [][Next]_vars
=============================================================================
