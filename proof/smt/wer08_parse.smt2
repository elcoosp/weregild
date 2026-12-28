; INV-id: WER-08
; Bounded decimal-digit grammar (EUR, minor scale 2), encoded at the integer level.
;
; Accepted token language L (stated precisely):
;   token := [sign] intpart [ "." fracpart ]
;   sign     := "+" | "-"            (absent means positive)
;   intpart  := DIGIT{1,6}           (1 to 6 ASCII decimal digits)
;   fracpart := DIGIT{1,2}           (1 to 2 ASCII decimal digits, only when "." is present)
; A token outside L (empty, sign-only, a bare ".", any non-digit byte other than the
; optional sign/dot, or more than 6 integer / 2 fraction digits) is rejected by the
; tokenizer/parse_exact with std.Malformed before any value exists; it has no tuple in
; this model. For EUR (minor_units = 2) every token in L parses exactly (no Inexact):
; claim 9 proves a 3rd fractional digit is inexact whenever it is non-zero.
;
; Integer encoding: a grammar value is (sgn, ip, kd, fd) with sgn in {-1,+1},
; 0 <= ip <= 999999 (the integer digits' value), kd in {0,1,2} fraction digits and
; 0 <= fd < 10^kd; minor = sgn * (100*ip + frac_hundredths(kd,fd)).
; Formatting for EUR is the fixed 2-decimal rendering: sign, ip = |minor| div 100,
; two fraction digits fd = |minor| mod 100.
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_NIA)
(set-option :random-seed 0)

(define-fun p10 ((k Int)) Int (ite (= k 0) 1 (ite (= k 1) 10 100)))
(define-fun frac_hundredths ((k Int) (f Int)) Int
  (ite (= k 0) 0 (ite (= k 1) (* 10 f) f)))
(define-fun minor ((s Int) (ip Int) (k Int) (f Int)) Int
  (* s (+ (* 100 ip) (frac_hundredths k f))))
(define-fun absv ((x Int)) Int (ite (< x 0) (- x) x))
(define-fun fsign ((m Int)) Int (ite (< m 0) -1 1))
(define-fun fip ((m Int)) Int (div (absv m) 100))
(define-fun ffd ((m Int)) Int (mod (absv m) 100))
(define-fun fmt_parse ((m Int)) Int
  (* (fsign m) (+ (* 100 (fip m)) (ffd m))))

; grammar-valid inputs (symbolic)
(declare-const sgn Int)
(declare-const ip Int)
(declare-const kd Int)
(declare-const fd Int)
(assert (or (= sgn -1) (= sgn 1)))
(assert (and (>= ip 0) (<= ip 999999)))
(assert (and (>= kd 0) (<= kd 2)))
(assert (and (>= fd 0) (< fd (p10 kd))))

(define-fun m () Int (minor sgn ip kd fd))

; Claim 1: parse-format-parse round-trip for 0 fraction digits.
(push)
(assert (and (= kd 0) (not (= (fmt_parse m) m))))
(check-sat)
(pop)

; Claim 2: parse-format-parse round-trip for 1 fraction digit.
(push)
(assert (and (= kd 1) (not (= (fmt_parse m) m))))
(check-sat)
(pop)

; Claim 3: parse-format-parse round-trip for 2 fraction digits.
(push)
(assert (and (= kd 2) (not (= (fmt_parse m) m))))
(check-sat)
(pop)

; Claim 4: EUR formatting is canonical: integer part is ip, fraction digits are the
; hundredths value, so 1 fraction digit is zero-padded to 2 ("1.5" -> "1.50").
(push)
(assert (not (and (= (fip m) ip) (= (ffd m) (frac_hundredths kd fd)))))
(check-sat)
(pop)

; Claim 5: the formatted value lies inside the grammar's integer bound (<= 6 integer
; digits, 0 <= fraction < 100, sign in {-1,1}).
(push)
(assert (not (and (>= (fip m) 0) (<= (fip m) 999999)
                  (>= (ffd m) 0) (< (ffd m) 100)
                  (or (= (fsign m) 1) (= (fsign m) -1)))))
(check-sat)
(pop)

; Claim 6: every grammar value fits the bounded minor range |minor| <= 99999999.
(push)
(assert (not (<= (absv m) 99999999)))
(check-sat)
(pop)

; Claim 7: zero canonicalizes to "0.00" (no negative zero); sign of zero is +1.
(push)
(assert (and (= m 0) (not (and (= (fsign m) 1) (= (fip m) 0) (= (ffd m) 0)
                               (= (fmt_parse m) 0)))))
(check-sat)
(pop)

; Claim 8: formatting is injective on the grammar value range: equal formatted
; (sign, integer digits, fraction digits) implies equal minor value.
(declare-const sgn2 Int)
(declare-const ip2 Int)
(declare-const kd2 Int)
(declare-const fd2 Int)
(assert (or (= sgn2 -1) (= sgn2 1)))
(assert (and (>= ip2 0) (<= ip2 999999)))
(assert (and (>= kd2 0) (<= kd2 2)))
(assert (and (>= fd2 0) (< fd2 (p10 kd2))))
(define-fun m2 () Int (minor sgn2 ip2 kd2 fd2))
(push)
(assert (and (= (fsign m) (fsign m2))
             (= (fip m) (fip m2))
             (= (ffd m) (ffd m2))
             (not (= m m2))))
(check-sat)
(pop)

; Claim 9: a 3rd fractional digit makes the value inexact at EUR scale (2 minor digits)
; unless it is zero: no integer minor m satisfies 10*m = 1000*ip + fd3 when fd3 mod 10 != 0.
(declare-const fd3 Int)
(push)
(assert (and (>= fd3 0) (< fd3 1000) (not (= (mod fd3 10) 0))))
(declare-const m3 Int)
(assert (= (* 10 m3) (+ (* 1000 ip) fd3)))
(check-sat)
(pop)
