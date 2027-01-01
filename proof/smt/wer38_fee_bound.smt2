; INV-id: WER-38
; Fee bounds for reconcile.settle_with_fee (minor units, integers).
; A payment of A >= 1 minor units carries a fee F = round(bps/10000 * A) computed once
; into minor units: with a rounding adjustment d (0 <= d < 10000) the rounded fee is
; the Euclidean quotient F of N = bps*A + d by 10000, i.e. N = 10000*F + R with
; 0 <= R < 10000. A single d models the caller's rounding (half-even, half-up or down
; all lie between floor and ceil), so the bounds below hold for every rounding mode.
; The accepted domain is 0 <= bps <= 10000 (rate above 10000 bps is refused first);
; the net A - F must be strictly positive and only the net is applied.
; The preconditions are satisfiable (e.g. A = 100, bps = 250, d = 0 gives F = 2, R = 5000).
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_NIA)
(set-option :random-seed 0)

; Claim 1: the fee never exceeds the payment and is never negative, whatever the rounding.
(push)
(declare-const A Int)
(declare-const bps Int)
(declare-const d Int)
(declare-const F Int)
(declare-const R Int)
(assert (and (>= A 1) (>= bps 0) (<= bps 10000) (>= d 0) (< d 10000)
             (= (+ (* bps A) d) (+ (* 10000 F) R))
             (>= R 0) (< R 10000)))
(assert (not (and (<= 0 F) (<= F A))))
(check-sat)
(pop)

; Claim 2: net plus fee is exactly the payment (net = A - F adds back to A).
(push)
(declare-const A Int)
(declare-const bps Int)
(declare-const d Int)
(declare-const F Int)
(declare-const R Int)
(assert (and (>= A 1) (>= bps 0) (<= bps 10000) (>= d 0) (< d 10000)
             (= (+ (* bps A) d) (+ (* 10000 F) R))
             (>= R 0) (< R 10000)))
(assert (not (and (= (+ (- A F) F) A)
                  (= F (- A (- A F))))))
(check-sat)
(pop)

; Claim 3: the net is non-negative, and the caller's `net > 0` guard is exactly F < A.
(push)
(declare-const A Int)
(declare-const bps Int)
(declare-const d Int)
(declare-const F Int)
(declare-const R Int)
(assert (and (>= A 1) (>= bps 0) (<= bps 10000) (>= d 0) (< d 10000)
             (= (+ (* bps A) d) (+ (* 10000 F) R))
             (>= R 0) (< R 10000)))
(assert (not (and (>= (- A F) 0)
                  (= (> (- A F) 0) (< F A)))))
(check-sat)
(pop)

; Claim 4: a rate above 10000 bps is outside the accepted domain: it always produces
; F >= A, so the `net > 0` guard fails and no valid call has bps > 10000.
(push)
(declare-const A Int)
(declare-const bps Int)
(declare-const d Int)
(declare-const F Int)
(declare-const R Int)
(assert (and (>= A 1) (> bps 10000) (>= d 0) (< d 10000)
             (= (+ (* bps A) d) (+ (* 10000 F) R))
             (>= R 0) (< R 10000)))
(assert (not (>= F A)))
(check-sat)
(pop)

; Claim 5: a zero rate leaves the payment untouched: F = 0 and net = A.
(push)
(declare-const A Int)
(declare-const bps Int)
(declare-const d Int)
(declare-const F Int)
(declare-const R Int)
(assert (and (>= A 1) (= bps 0) (>= d 0) (< d 10000)
             (= (+ (* bps A) d) (+ (* 10000 F) R))
             (>= R 0) (< R 10000)))
(assert (not (and (= F 0) (= (- A F) A))))
(check-sat)
(pop)

; Claim 6: monotone rate: for bps1 <= bps2 with the same rounding adjustment d, the
; rounded fees satisfy F1 <= F2.
(push)
(declare-const A Int)
(declare-const bps1 Int)
(declare-const bps2 Int)
(declare-const d Int)
(declare-const F1 Int)
(declare-const F2 Int)
(declare-const R1 Int)
(declare-const R2 Int)
(assert (and (>= A 1) (>= bps1 0) (<= bps1 bps2) (<= bps2 10000) (>= d 0) (< d 10000)
             (= (+ (* bps1 A) d) (+ (* 10000 F1) R1)) (>= R1 0) (< R1 10000)
             (= (+ (* bps2 A) d) (+ (* 10000 F2) R2)) (>= R2 0) (< R2 10000)))
(assert (not (<= F1 F2)))
(check-sat)
(pop)
