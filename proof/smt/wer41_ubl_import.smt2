; INV-id: WER-41
; UBL 2.1 import (weregild.einvoice.parse_ubl / parse_ubl_credit_note).
; Two algebraic claims of the importer are checked here; the refusal surface (BadXml,
; UnsupportedElement, UnsupportedEntity, AmountMismatch, ...) is pinned by the tests in
; weregild/einvoice_import_tests.blood.
;
;   (1) the predefined entities escape_xml emits decode back to the character they stand
;       for (xe_unescape of the entity text is the original character), every entity is
;       distinct and every other character passes through both maps unchanged. The two
;       quote entities (&quot; and &apos;) follow the same shape; '&apos;' is modelled and
;       the double-quote entity is left to the round-trip test.
;   (2) the VAT percentage text a document carries round-trips to the basis points the
;       line holds: for every bps in 0..100000000, (bps div 100) * 100 + (bps mod 100) = bps,
;       which is what vat_percent_text writes and ubl_bps reads back, and a one-digit
;       fraction is padded to hundredths (20.5 is 2050 bps, not 205).
;
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic ALL)
(set-option :random-seed 0)

(define-fun esc ((c String)) String
  (ite (= c "<") "&lt;"
    (ite (= c ">") "&gt;"
      (ite (= c "&") "&amp;"
        (ite (= c "'") "&apos;"
          c)))))

(define-fun unesc ((s String)) String
  (ite (= s "&lt;") "<"
    (ite (= s "&gt;") ">"
      (ite (= s "&amp;") "&"
        (ite (= s "&apos;") "'"
          s)))))

; Claim 1: unescape(escape(c)) = c for every metacharacter modelled.
(push)
(assert (not (and (= (unesc (esc "<")) "<")
                  (= (unesc (esc ">")) ">")
                  (= (unesc (esc "&")) "&")
                  (= (unesc (esc "'")) "'"))))
(check-sat)
(pop)

; Claim 2: the entities are distinct, so unescape is a function and no escaped text can
; be read as another character.
(push)
(assert (not (distinct (esc "<") (esc ">") (esc "&") (esc "'"))))
(check-sat)
(pop)

; Claim 3: an ordinary character is unchanged by both maps.
(push)
(declare-const c String)
(assert (and (distinct c "<") (distinct c ">") (distinct c "&") (distinct c "'")))
(assert (not (str.contains c "&")))
(assert (not (and (= (esc c) c) (= (unesc c) c))))
(check-sat)
(pop)

; Claim 4: no escaped metacharacter leaves a raw markup byte behind.
(push)
(declare-const c String)
(assert (or (= c "<") (= c ">") (= c "&")))
(assert (or (str.contains (esc c) "<") (str.contains (esc c) ">")))
(check-sat)
(pop)

; Claim 5: the VAT percent text round trip (whole part, then the hundredths).
(push)
(declare-const bps Int)
(assert (and (<= 0 bps) (<= bps 100000000)))
(assert (not (= (+ (* (div bps 100) 100) (mod bps 100)) bps)))
(check-sat)
(pop)

; Claim 6: a percent written with one decimal digit is read back at hundredths.
(push)
(declare-const tenths Int)
(assert (and (<= 0 tenths) (<= tenths 1000000000)))
(assert (not (= (+ (* (div tenths 10) 100) (* (mod tenths 10) 10)) (* tenths 10))))
(check-sat)
(pop)
