; INV-id: WER-06
; Half-even rounding: total function, error <= 1/2 unit, ties to even.
; Domain: unbounded integers (QF_NIA). Numerator N in Z, denominator D > 0.
; Q, R are the Euclidean quotient/remainder: N = D*Q + R, 0 <= R < D.
; P = Q + inc where inc = 1 when 2R > D, or when 2R = D and Q is odd.
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_NIA)
(set-option :random-seed 0)
(declare-const N Int)
(declare-const D Int)
(assert (> D 0))
(declare-const Q Int)
(declare-const R Int)
(assert (= N (+ (* D Q) R)))
(assert (and (>= R 0) (< R D)))
(declare-const twoR Int)
(assert (= twoR (* 2 R)))
(declare-const inc Int)
(assert (= inc (ite (> twoR D) 1 (ite (= twoR D) (ite (= (mod Q 2) 1) 1 0) 0))))
(declare-const P Int)
(assert (= P (+ Q inc)))
(declare-const E Int)
(assert (= E (- (* P D) N)))
; Claim 1: |P - N/D| <= 1/2  <=>  2*|P*D - N| <= D.
(push)
(assert (> (* 2 (ite (>= E 0) E (- E))) D))
(check-sat)
(pop)
; Claim 2: exact ties go to the even neighbour: 2R = D => P is even.
(push)
(assert (and (= twoR D) (not (= (mod P 2) 0))))
(check-sat)
(pop)
; Claim 3: the half-even rule is a function: any two integers satisfying the
; nearest-with-ties-to-even specification are equal.
(declare-const P1 Int)
(declare-const P2 Int)
(declare-const E1 Int)
(declare-const E2 Int)
(assert (= E1 (- (* P1 D) N)))
(assert (= E2 (- (* P2 D) N)))
(push)
(assert (and
  (<= (* 2 (ite (>= E1 0) E1 (- E1))) D)
  (=> (= (* 2 (ite (>= E1 0) E1 (- E1))) D) (= (mod P1 2) 0))
  (<= (* 2 (ite (>= E2 0) E2 (- E2))) D)
  (=> (= (* 2 (ite (>= E2 0) E2 (- E2))) D) (= (mod P2 2) 0))
  (not (= P1 P2))))
(check-sat)
(pop)
; Claim 4: integer fixed point, N = D*K => P = K.
(declare-const K Int)
(push)
(assert (= N (* D K)))
(assert (not (= P K)))
(check-sat)
(pop)
