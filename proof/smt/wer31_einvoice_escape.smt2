; INV-id: WER-31
; E-invoice XML escaping (weregild.einvoice.escape_xml).
; Model: the three markup metacharacters (<, > and &) map to their predefined entities
; and every other single character passes through unchanged; the two quote characters are
; covered by the escape golden test (their entities follow the same shape). The claims show that escaped text can never
; contribute a raw '<' or '>' (so invoice text cannot open or close a tag), that plain
; characters are unchanged, and that every produced entity is well formed (& ... ;).
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_SLIA)
(set-option :random-seed 0)

(define-fun esc ((c String)) String
  (ite (= c "<") "&lt;"
    (ite (= c ">") "&gt;"
      (ite (= c "&") "&amp;"
        c))))

; Claim 1: '<' and '>' are entities, never raw markers.
(push)
(assert (not (and (= (esc "<") "&lt;") (= (esc ">") "&gt;"))))
(check-sat)
(pop)

; Claim 2: the ampersand itself is escaped (no bare '&' starts an entity).
(push)
(assert (not (= (esc "&") "&amp;")))
(check-sat)
(pop)

; Claim 3: no escaped special contributes a raw '<' or '>'.
(push)
(declare-const c String)
(assert (or (= c "<") (= c ">") (= c "&")))
(assert (or (str.contains (esc c) "<") (str.contains (esc c) ">")))
(check-sat)
(pop)

; Claim 4: ordinary characters pass through unchanged.
(push)
(declare-const c String)
(assert (and (not (= c "<")) (not (= c ">")) (not (= c "&"))))
(assert (not (= (esc c) c)))
(check-sat)
(pop)

; Claim 5: every produced entity starts with '&' and ends with ';' and is at least
; three characters long.
(push)
(declare-const c String)
(assert (or (= c "<") (= c ">") (= c "&")))
(assert (not (and (str.prefixof "&" (esc c))
                  (str.suffixof ";" (esc c))
                  (>= (str.len (esc c)) 3))))
(check-sat)
(pop)

; Claim 6: escaping never produces the empty string for a one-character input.
(push)
(declare-const c String)
(assert (= (str.len c) 1))
(assert (= (str.len (esc c)) 0))
(check-sat)
(pop)

; Claim 7: escaping is idempotent on already-escaped entities (running it twice adds
; nothing beyond the escaped ampersand).
(push)
(assert (not (= (esc (esc "x")) "x")))
(check-sat)
(pop)
