; INV-id: WER-14
; FX cross-rate conversion: single rounding of A * from / to into integer minor
; units. Domain: unbounded integers (QF_NIA): amount A >= 0, from > 0, to > 0,
; all seven decimal.Rounding modes (M = 0..6).
; Q, R are the Euclidean quotient/remainder of N = A*from by to:
;   N = to*Q + R, 0 <= R < to, P = Q + inc.
; Modes: 0 HalfEven, 1 HalfAwayFromZero, 2 HalfTowardZero, 3 TowardZero,
;        4 AwayFromZero, 5 Ceiling, 6 Floor.
; Expected output for all negated claims: unsat.
(set-logic QF_NIA)
(set-option :random-seed 0)
(declare-const A Int)
(declare-const fr Int)
(declare-const to Int)
(declare-const M Int)
(assert (>= A 0))
(assert (> fr 0))
(assert (> to 0))
(assert (>= M 0))
(assert (<= M 6))
(declare-const N Int)
(assert (= N (* A fr)))
(declare-const Q Int)
(declare-const R Int)
(assert (= N (+ (* to Q) R)))
(assert (and (>= R 0) (< R to)))
(declare-const twoR Int)
(assert (= twoR (* 2 R)))
(declare-const inc Int)
(assert (=> (= M 0) (= inc (ite (> twoR to) 1 (ite (= twoR to) (ite (= (mod Q 2) 1) 1 0) 0)))))
(assert (=> (= M 1) (= inc (ite (>= twoR to) 1 0))))
(assert (=> (= M 2) (= inc (ite (> twoR to) 1 0))))
(assert (=> (= M 3) (= inc 0)))
(assert (=> (= M 4) (= inc (ite (> R 0) 1 0))))
(assert (=> (= M 5) (= inc (ite (> R 0) 1 0))))
(assert (=> (= M 6) (= inc 0)))
(declare-const P Int)
(assert (= P (+ Q inc)))
; Claim 1: same-currency identity: from == to > 0 => P == A, every mode.
(push)
(assert (= fr to))
(assert (not (= P A)))
(check-sat)
(pop)
; Claim 2: nearest-unit bound for the three nearest modes:
;   2 * |P*to - A*from| <= to  <=>  |P - A*from/to| <= 1/2 unit.
(declare-const E Int)
(assert (= E (- (* P to) N)))
(push)
(assert (or (= M 0) (= M 1) (= M 2)))
(assert (> (* 2 (ite (>= E 0) E (- E))) to))
(check-sat)
(pop)
; Claim 3: all seven modes are within one minor unit:
;   |P*to - A*from| < to  <=>  |P - A*from/to| < 1 unit.
(push)
(assert (>= (ite (>= E 0) E (- E)) to))
(check-sat)
(pop)
; Claim 4: a non-negative amount never converts to a negative minor amount.
(push)
(assert (< P 0))
(check-sat)
(pop)
