; INV-id: WER-37
; Converted settlement cascade: 2 invoices and 2 payments, symbolic amounts and
; symbolic reference order (minor units, integers).
; Every payment is converted once into the invoice currency before the cascade
; (WER-14 single rounding, |P - C*rate| < 1 minor unit of the invoice currency;
; the conversion bound itself is proved in wer14_fx_identity_bounds.smt2), so
; this file takes the converted amounts p, q >= 0 as integer inputs.
; Grosses g1, g2 >= 0; reference order r in {0,1,2}: payment targets invoice 1,
; invoice 2, or none, then cascades over invoice 1 then invoice 2 in input order.
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_LIA)
(set-option :random-seed 0)

(define-fun mn ((x Int) (y Int)) Int (ite (< x y) x y))
(define-fun cap ((due Int) (x Int)) Int (ite (> x 0) (mn due x) 0))
(define-fun rtake ((g Int) (paid Int) (x Int) (hit Int)) Int
  (ite (= hit 1) (cap (- g paid) x) 0))
(define-fun pa1 ((paid1 Int) (paid2 Int) (g1 Int) (g2 Int) (r Int) (x Int)) Int
  (let ((t1 (rtake g1 paid1 x (ite (= r 0) 1 0)))
        (t2 (rtake g2 paid2 x (ite (= r 1) 1 0))))
    (let ((a1 (+ paid1 t1))
          (a2 (+ paid2 t2))
          (rem0 (- x (+ t1 t2))))
      (let ((c1 (cap (- g1 a1) rem0)))
        (+ a1 c1)))))
(define-fun pa2 ((paid1 Int) (paid2 Int) (g1 Int) (g2 Int) (r Int) (x Int)) Int
  (let ((t1 (rtake g1 paid1 x (ite (= r 0) 1 0)))
        (t2 (rtake g2 paid2 x (ite (= r 1) 1 0))))
    (let ((a1 (+ paid1 t1))
          (a2 (+ paid2 t2))
          (rem0 (- x (+ t1 t2))))
      (let ((c1 (cap (- g1 a1) rem0)))
        (let ((rem1 (- rem0 c1)))
          (+ a2 (cap (- g2 a2) rem1)))))))
(define-fun left ((paid1 Int) (paid2 Int) (g1 Int) (g2 Int) (r Int) (x Int)) Int
  (let ((t1 (rtake g1 paid1 x (ite (= r 0) 1 0)))
        (t2 (rtake g2 paid2 x (ite (= r 1) 1 0))))
    (let ((a1 (+ paid1 t1))
          (a2 (+ paid2 t2))
          (rem0 (- x (+ t1 t2))))
      (let ((c1 (cap (- g1 a1) rem0)))
        (let ((rem1 (- rem0 c1)))
          (let ((c2 (cap (- g2 a2) rem1)))
            (- rem1 c2)))))))

; State after the first payment (p, reference r1), then after the second (q, r2).
(define-fun m1 ((g1 Int) (g2 Int) (p Int) (r1 Int)) Int (pa1 0 0 g1 g2 r1 p))
(define-fun m2 ((g1 Int) (g2 Int) (p Int) (r1 Int)) Int (pa2 0 0 g1 g2 r1 p))
(define-fun f1 ((g1 Int) (g2 Int) (p Int) (r1 Int) (q Int) (r2 Int)) Int
  (pa1 (m1 g1 g2 p r1) (m2 g1 g2 p r1) g1 g2 r2 q))
(define-fun f2 ((g1 Int) (g2 Int) (p Int) (r1 Int) (q Int) (r2 Int)) Int
  (pa2 (m1 g1 g2 p r1) (m2 g1 g2 p r1) g1 g2 r2 q))
(define-fun lft ((g1 Int) (g2 Int) (p Int) (r1 Int) (q Int) (r2 Int)) Int
  (+ (left 0 0 g1 g2 r1 p)
     (left (m1 g1 g2 p r1) (m2 g1 g2 p r1) g1 g2 r2 q)))

; Claim 1: total applied never exceeds the sum of the converted payments.
(push)
(declare-const g1 Int)
(declare-const g2 Int)
(declare-const p Int)
(declare-const q Int)
(declare-const r1 Int)
(declare-const r2 Int)
(assert (and (>= g1 0) (>= g2 0) (>= p 0) (>= q 0)
             (>= r1 0) (<= r1 2) (>= r2 0) (<= r2 2)))
(assert (not (<= (+ (f1 g1 g2 p r1 q r2) (f2 g1 g2 p r1 q r2)) (+ p q))))
(check-sat)
(pop)

; Claim 2: no invoice is credited above its gross and none is credited below zero.
(push)
(declare-const g1 Int)
(declare-const g2 Int)
(declare-const p Int)
(declare-const q Int)
(declare-const r1 Int)
(declare-const r2 Int)
(assert (and (>= g1 0) (>= g2 0) (>= p 0) (>= q 0)
             (>= r1 0) (<= r1 2) (>= r2 0) (<= r2 2)))
(assert (not (and (>= (f1 g1 g2 p r1 q r2) 0) (<= (f1 g1 g2 p r1 q r2) g1)
                  (>= (f2 g1 g2 p r1 q r2) 0) (<= (f2 g1 g2 p r1 q r2) g2))))
(check-sat)
(pop)

; Claim 3: the leftover (unapplied) is exactly sum(P) - sum(paid_i) and is
; non-negative.
(push)
(declare-const g1 Int)
(declare-const g2 Int)
(declare-const p Int)
(declare-const q Int)
(declare-const r1 Int)
(declare-const r2 Int)
(assert (and (>= g1 0) (>= g2 0) (>= p 0) (>= q 0)
             (>= r1 0) (<= r1 2) (>= r2 0) (<= r2 2)))
(assert (not (and
  (>= (lft g1 g2 p r1 q r2) 0)
  (= (lft g1 g2 p r1 q r2)
     (- (+ p q) (+ (f1 g1 g2 p r1 q r2) (f2 g1 g2 p r1 q r2)))))))
(check-sat)
(pop)

; Claim 4: a payment converted to zero or below cannot be applied (it credits
; no invoice, from any in-range settled state and any reference order).
(push)
(declare-const g1 Int)
(declare-const g2 Int)
(declare-const paid1 Int)
(declare-const paid2 Int)
(declare-const r Int)
(declare-const x Int)
(assert (and (>= g1 0) (>= g2 0) (>= paid1 0) (<= paid1 g1)
             (>= paid2 0) (<= paid2 g2) (>= r 0) (<= r 2) (<= x 0)))
(assert (not (and (= (pa1 paid1 paid2 g1 g2 r x) paid1)
                  (= (pa2 paid1 paid2 g1 g2 r x) paid2))))
(check-sat)
(pop)

; Claim 5: applied amounts are exact integers in minor units with no rounding
; residue: sum(paid_i) + leftover = sum(P), and the leftover is exactly the
; total converted money above the total gross (reference order and split do not
; lose or create a minor unit).
(push)
(declare-const g1 Int)
(declare-const g2 Int)
(declare-const p Int)
(declare-const q Int)
(declare-const r1 Int)
(declare-const r2 Int)
(assert (and (>= g1 0) (>= g2 0) (>= p 0) (>= q 0)
             (>= r1 0) (<= r1 2) (>= r2 0) (<= r2 2)))
(assert (not (and
  (= (+ (+ (f1 g1 g2 p r1 q r2) (f2 g1 g2 p r1 q r2)) (lft g1 g2 p r1 q r2))
     (+ p q))
  (= (lft g1 g2 p r1 q r2)
     (- (+ p q) (mn (+ p q) (+ g1 g2)))))))
(check-sat)
(pop)
