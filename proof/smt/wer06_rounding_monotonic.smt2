; INV-id: WER-06
; Monotonicity of single-rounded scaling: for a >= 0, t > 0, 0 <= k1 <= k2,
; round_div(a*k1, t) <= round_div(a*k2, t) in every one of the seven modes.
; Domain: unbounded integers (QF_NIA). Expected output: unsat.
; Modes: 0 HalfEven, 1 HalfAwayFromZero, 2 HalfTowardZero, 3 TowardZero,
;        4 AwayFromZero, 5 Ceiling, 6 Floor.
; For non-negative numerators the seven modes reduce to the increments below.
(set-logic QF_NIA)
(set-option :random-seed 0)
(declare-const A Int)
(declare-const T Int)
(declare-const K1 Int)
(declare-const K2 Int)
(declare-const M Int)
(assert (>= A 0))
(assert (> T 0))
(assert (>= K1 0))
(assert (<= K1 K2))
(assert (>= M 0))
(assert (<= M 6))
(declare-const N1 Int)
(declare-const N2 Int)
(assert (= N1 (* A K1)))
(assert (= N2 (* A K2)))
(declare-const Q1 Int)
(declare-const R1 Int)
(declare-const Q2 Int)
(declare-const R2 Int)
(assert (= N1 (+ (* T Q1) R1)))
(assert (and (>= R1 0) (< R1 T)))
(assert (= N2 (+ (* T Q2) R2)))
(assert (and (>= R2 0) (< R2 T)))
(declare-const inc1 Int)
(declare-const inc2 Int)
(assert (=> (= M 0) (and
  (= inc1 (ite (> (* 2 R1) T) 1 (ite (= (* 2 R1) T) (ite (= (mod Q1 2) 1) 1 0) 0)))
  (= inc2 (ite (> (* 2 R2) T) 1 (ite (= (* 2 R2) T) (ite (= (mod Q2 2) 1) 1 0) 0))))))
(assert (=> (= M 1) (and
  (= inc1 (ite (>= (* 2 R1) T) 1 0))
  (= inc2 (ite (>= (* 2 R2) T) 1 0)))))
(assert (=> (= M 2) (and
  (= inc1 (ite (> (* 2 R1) T) 1 0))
  (= inc2 (ite (> (* 2 R2) T) 1 0)))))
(assert (=> (= M 3) (and (= inc1 0) (= inc2 0))))
(assert (=> (= M 4) (and (= inc1 (ite (> R1 0) 1 0)) (= inc2 (ite (> R2 0) 1 0)))))
(assert (=> (= M 5) (and (= inc1 (ite (> R1 0) 1 0)) (= inc2 (ite (> R2 0) 1 0)))))
(assert (=> (= M 6) (and (= inc1 0) (= inc2 0))))
(declare-const P1 Int)
(declare-const P2 Int)
(assert (= P1 (+ Q1 inc1)))
(assert (= P2 (+ Q2 inc2)))
; Negated claim: round_div(a*k1, t) > round_div(a*k2, t).
(assert (> P1 P2))
(check-sat)
