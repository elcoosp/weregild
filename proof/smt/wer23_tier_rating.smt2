; INV-id: WER-23
; Tier rating over integer minor units: two tiers with up_to caps c1 <= c2 and
; non-negative unit prices p1, p2, quantity q >= 0. Graduated pricing prices
; each slice at its tier price; volume pricing prices the whole quantity at the
; reached tier price. Both round each line once (integer minor unit product is
; exact, so the single rounding increment is zero in every mode).
; Domain: unbounded integers (QF_NIA); all seven rounding modes via M = 0..6.
; Expected output for all negated claims: unsat.
(set-logic QF_NIA)
(set-option :random-seed 0)
(declare-const c1 Int)
(declare-const c2 Int)
(declare-const p1 Int)
(declare-const p2 Int)
(declare-const M Int)
(assert (>= c1 0))
(assert (>= c2 c1))
(assert (>= p1 0))
(assert (>= p2 0))
(assert (>= M 0))
(assert (<= M 6))
; Graduated slices: s1 = min(q, c1), s2 = min(max(q - c1, 0), c2 - c1).
(define-fun s1 ((q Int)) Int (ite (<= q c1) q c1))
(define-fun r1 ((q Int)) Int (- q (s1 q)))
(define-fun s2 ((q Int)) Int (ite (<= (r1 q) (- c2 c1)) (r1 q) (- c2 c1)))
(define-fun grad ((q Int)) Int (+ (* p1 (s1 q)) (* p2 (s2 q))))
(declare-const q Int)
(assert (>= q 0))
; Claim 1: graduated total equals the explicit piecewise formula.
(push)
(assert (not (= (grad q)
  (ite (<= q c1) (* p1 q)
    (ite (<= q c2) (+ (* p1 c1) (* p2 (- q c1)))
      (+ (* p1 c1) (* p2 (- c2 c1))))))))
(check-sat)
(pop)
; Claim 2: graduated total is non-decreasing in q (p1, p2 >= 0).
(declare-const q2 Int)
(assert (>= q2 q))
(push)
(assert (< (grad q2) (grad q)))
(check-sat)
(pop)
; Claim 3: slices are non-negative and cover exactly min(q, c2).
(push)
(assert (not (and (>= (s1 q) 0) (>= (s2 q) 0)
                  (= (+ (s1 q) (s2 q)) (ite (<= q c2) q c2)))))
(check-sat)
(pop)
; Volume pricing: whole quantity at the reached tier price; the reached price
; is p1 when q <= c1, otherwise p2 (the last tier also catches q > c2).
(define-fun ptier ((q Int)) Int (ite (<= q c1) p1 p2))
(define-fun vol ((q Int)) Int (* q (ptier q)))
; Explicit single-rounding model of the volume line (denominator 1).
(declare-const Nv Int)
(declare-const Qv Int)
(declare-const Rv Int)
(declare-const incv Int)
(declare-const totalv Int)
(assert (= Nv (* q (ptier q))))
(assert (= Nv (+ Qv Rv)))
(assert (and (>= Rv 0) (< Rv 1)))
(assert (=> (= M 0) (= incv (ite (> (* 2 Rv) 1) 1 (ite (= (* 2 Rv) 1) (ite (= (mod Qv 2) 1) 1 0) 0)))))
(assert (=> (= M 1) (= incv (ite (>= (* 2 Rv) 1) 1 0))))
(assert (=> (= M 2) (= incv (ite (> (* 2 Rv) 1) 1 0))))
(assert (=> (= M 3) (= incv 0)))
(assert (=> (= M 4) (= incv (ite (> Rv 0) 1 0))))
(assert (=> (= M 5) (= incv (ite (> Rv 0) 1 0))))
(assert (=> (= M 6) (= incv 0)))
(assert (= totalv (+ Qv incv)))
; Claim 4: volume total = round(q * p_tier(q)) = piecewise price.
(push)
(assert (not (and (= totalv (vol q))
                  (= (vol q) (ite (<= q c1) (* q p1) (* q p2))))))
(check-sat)
(pop)
; Claim 5: volume total is non-decreasing in q when prices are non-decreasing
; across tiers (p1 <= p2). Without p1 <= p2 a boundary cliff can make the
; volume total decrease; that is a property of volume pricing, not a bug.
(declare-const q2v Int)
(assert (>= q2v q))
(push)
(assert (<= p1 p2))
(assert (< (vol q2v) (vol q)))
(check-sat)
(pop)
; Claim 6: zero quantity produces zero total in both modes.
(push)
(assert (not (and (= (grad 0) 0) (= (vol 0) 0))))
(check-sat)
(pop)
