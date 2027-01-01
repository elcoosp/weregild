----------------------- MODULE weregild_pdf -----------------------
(*
  Protocol-level TLA+ model of weregild's PDF 1.7 emitter and its
  independent validator oracle (WER-16).

  Modelled from weregild.pdf.build_pages, weregild.pdf.render_invoice and
  weregild.pdf.layout_invoice:

    - a finite invoice scenario is a row count in
      {0, 1, 5, 31, 32, 33, 64, 65} and one of five amount shapes
      (positive EUR, negative EUR, zero EUR, JPY, KWD);
    - the layout emits body(v) = if rows = 0 then 1
      else ceil(rows / 32) pages; page p carries its rows, the
      "Page p of M" label, and the final page carries the exact
      Subtotal: / Tax: / Total: lines;
    - the PDF object layout is one Catalog (1), one Pages (2), for each
      page p a Page object (2p+1) and a Contents stream (2p+2), and one
      shared Helvetica Font object (3 + 2*body) whose /Count, /Kids and
      /Length entries are exact;
    - byte offsets are accumulated in object order: header prefix length
      plus the lengths of the preceding "id 0 obj ... endobj" blocks;
      the xref table records entry 0 (free) and one entry per object,
      startxref and the trailer /Size carry the xref offset and object
      count, and the document ends with %%EOF.

  Independent validator oracle (never calls the emitter accumulators):
    OracleWalk recomputes each object offset from the emitted object bodies
    with its own block-length arithmetic, OracleXrefOk checks the written
    xref entries, count, startxref and trailer pointer against that walk,
    OracleHeaderOk / OracleFooterOk check the byte framing, OraclePagesOk
    counts the emitted /Type /Page objects and compares them with the
    expected page count for the row count, and OracleTotalsOk checks the
    extracted lines carry the exact subtotal, tax and total. WrongOracle
    shifts the oracle offsets by one so the mutant proves OracleAgreement
    is not an identity copy of the implementation predicates.

  Main config checks against the oracle:
    TypeOk                   : state domains and document shape
    ObjectLayoutOk           : object count 3 + 2*pages, fixed object order
                               and sequential object ids
    HeaderOk                 : the emitted document starts with %PDF-1.7
    FooterOk                 : the emitted document ends with %%EOF
    XrefCountOk              : k+1 xref entries with the free entry first
    XrefEntryMatchesActual   : every written xref offset equals its object's
                               actual byte offset in the emitted layout
    XrefPointerMatchesActual : startxref and xrefOffset equal the actual xref
                               table offset
    XrefSpansObjects         : offsets are strictly increasing and inside
                               [0, xrefOffset)
    ActualPagesOk            : emitted Page objects = ceil(rows/32) min 1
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
    WrongOracle                : the independent oracle offsets are off by one
*)
EXTENDS Naturals, Integers, Sequences, FiniteSets

CONSTANTS
  WrongHeader,
  MissingEof,
  WrongXrefOffset,
  MissingTotals,
  NonDeterministicTimestamp,
  WrongOracle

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

HeaderText == IF WrongHeader THEN "%PDF-1.6\n" ELSE "%PDF-1.7\n"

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

StartsWith(s, pre) ==
  Len(s) >= Len(pre) /\ SubSeq(s, 1, Len(pre)) = pre

EndsWith(s, suf) ==
  Len(s) >= Len(suf) /\ SubSeq(s, Len(s) - Len(suf) + 1, Len(s)) = suf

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
  ELSE (IF i = 1 THEN "" ELSE " ") \o NatToStr(3 + 2 * (i - 1))
       \o " 0 R" \o KidsRec(pages, i + 1)

PagesBody(pages) ==
  "<< /Type /Pages /Kids [" \o KidsRec(pages, 1) \o "] /Count "
  \o NatToStr(pages) \o " >>"

PageBody(p, pages) ==
  "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 "
  \o NatToStr(3 + 2 * pages) \o " 0 R >> >> /Contents "
  \o NatToStr(4 + 2 * (p - 1)) \o " 0 R >>"

ContentBody(content) ==
  "<< /Length " \o NatToStr(Len(content)) \o " >>\nstream\n"
  \o content \o "endstream"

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

ExpectedHeader == "%PDF-1.7\n"

RECURSIVE OracleWalk(_, _, _, _)
OracleWalk(objs, i, acc, outs) ==
  IF i > Len(objs)
  THEN [offs |-> outs, end |-> acc]
  ELSE LET step == Len(NatToStr(objs[i].id)) + 7 + Len(objs[i].body) + 8
           written == acc + (IF WrongOracle THEN 1 ELSE 0)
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

OracleHeaderOk(d) == StartsWith(d.header, "%PDF-1.7")

OracleFooterOk(d) == EndsWith(d.footer, "%%EOF")

OraclePageCount(d) ==
  Cardinality({i \in 1..Len(d.objects): d.objects[i].kind = "page"})

OraclePagesOk(d) == OraclePageCount(d) = ExpectedPages(d.rows)

OracleTotalsOk(d) ==
  LET ls == {d.lines[i] : i \in 1..Len(d.lines)}
  IN /\ ("Subtotal: " \o d.shape.sub) \in ls
     /\ ("Tax: " \o d.shape.tax) \in ls
     /\ ("Total: " \o d.shape.tot) \in ls

OracleReport(d) ==
  [ headerOk |-> OracleHeaderOk(d),
    footerOk |-> OracleFooterOk(d),
    xrefOk |-> OracleXrefOk(d),
    pagesOk |-> OraclePagesOk(d),
    totalsOk |-> OracleTotalsOk(d) ]

(* ---------------- implementation predicates and invariants ------- *)

LineSet == {pdf.lines[i] : i \in 1..Len(pdf.lines)}

HeaderOk == StartsWith(pdf.header, "%PDF-1.7")

FooterOk == EndsWith(pdf.footer, "%%EOF")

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

ActualPagesOk ==
  Cardinality({i \in 1..Len(pdf.objects): pdf.objects[i].kind = "page"})
  = ExpectedPages(pdf.rows)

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
  /\ OracleXrefOk(pdf)
     = (XrefCountOk /\ XrefEntryMatchesActual
        /\ XrefPointerMatchesActual /\ XrefSpansObjects)
  /\ OraclePagesOk(pdf) = (ActualPagesOk /\ PageLabelsPresent)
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
  /\ XrefCountOk
  /\ XrefEntryMatchesActual
  /\ XrefPointerMatchesActual
  /\ XrefSpansObjects
  /\ ActualPagesOk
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
