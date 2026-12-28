; INV-id: WER-12
; Proration bounds: for amount A >= 0, total T > 0, 0 <= kept K <= T,
;   P = round(A*K/T) satisfies 0 <= P <= A in all seven rounding modes, and
;   round(A*T/T) = A exactly (full-period identity).
; Domain: unbounded integers (QF_NIA); the implementation's i64 overflow is a
; declared std.Overflow, so this covers every successful return.
; Modes: 0 HalfEven, 1 HalfAwayFromZero, 2 HalfTowardZero, 3 TowardZero,
;        4 AwayFromZero, 5 Ceiling, 6 Floor.
; Expected output for both negated claims: unsat.
(set-logic QF_NIA)
(set-option :random-seed 0)
(declare-const A Int)
(declare-const K Int)
(declare-const T Int)
(declare-const M Int)
(assert (>= A 0))
(assert (> T 0))
(assert (>= K 0))
(assert (<= K T))
(assert (>= M 0))
(assert (<= M 6))
(declare-const N Int)
(assert (= N (* A K)))
(declare-const Q Int)
(declare-const R Int)
(assert (= N (+ (* T Q) R)))
(assert (and (>= R 0) (< R T)))
(declare-const twoR Int)
(assert (= twoR (* 2 R)))
(declare-const inc Int)
(assert (=> (= M 0) (= inc (ite (> twoR T) 1 (ite (= twoR T) (ite (= (mod Q 2) 1) 1 0) 0)))))
(assert (=> (= M 1) (= inc (ite (>= twoR T) 1 0))))
(assert (=> (= M 2) (= inc (ite (> twoR T) 1 0))))
(assert (=> (= M 3) (= inc 0)))
(assert (=> (= M 4) (= inc (ite (> R 0) 1 0))))
(assert (=> (= M 5) (= inc (ite (> R 0) 1 0))))
(assert (=> (= M 6) (= inc 0)))
(declare-const P Int)
(assert (= P (+ Q inc)))
; Claim 1: 0 <= P <= A.
(push)
(assert (not (and (>= P 0) (<= P A))))
(check-sat)
(pop)
; Claim 2: full-period identity, K = T => P = A.
(push)
(assert (= K T))
(assert (not (= P A)))
(check-sat)
(pop)
