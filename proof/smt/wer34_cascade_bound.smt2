; INV-id: WER-34
; Multi-invoice cascade bound for one payment (minor units, integers).
; A payment p >= 0 is applied in invoice order over three invoices of grosses g1, g2, g3:
; a1 = min(g1, p), r1 = p - a1, a2 = min(g2, r1), r2 = r1 - a2, a3 = min(g3, r2),
; r3 = r2 - a3 (the unapplied remainder). Two payments p and q are also applied in turn to
; a single invoice of gross g to bound the repeated settlement.
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_LIA)
(set-option :random-seed 0)

(define-fun mn ((x Int) (y Int)) Int (ite (< x y) x y))
(define-fun a1 ((g1 Int) (p Int)) Int (mn g1 p))
(define-fun r1 ((g1 Int) (p Int)) Int (- p (a1 g1 p)))
(define-fun a2 ((g1 Int) (g2 Int) (p Int)) Int (mn g2 (r1 g1 p)))
(define-fun r2 ((g1 Int) (g2 Int) (p Int)) Int (- (r1 g1 p) (a2 g1 g2 p)))
(define-fun a3 ((g1 Int) (g2 Int) (g3 Int) (p Int)) Int (mn g3 (r2 g1 g2 p)))
(define-fun r3 ((g1 Int) (g2 Int) (g3 Int) (p Int)) Int (- (r2 g1 g2 p) (a3 g1 g2 g3 p)))

; Claim 1: every applied amount stays inside its own invoice's gross.
(push)
(declare-const g1 Int)
(declare-const g2 Int)
(declare-const g3 Int)
(declare-const p Int)
(assert (and (>= g1 0) (>= g2 0) (>= g3 0) (>= p 0)))
(assert (not (and (>= (a1 g1 p) 0) (<= (a1 g1 p) g1)
                  (>= (a2 g1 g2 p) 0) (<= (a2 g1 g2 p) g2)
                  (>= (a3 g1 g2 g3 p) 0) (<= (a3 g1 g2 g3 p) g3))))
(check-sat)
(pop)

; Claim 2: applied plus unapplied equals the payment (no money created).
(push)
(declare-const g1 Int)
(declare-const g2 Int)
(declare-const g3 Int)
(declare-const p Int)
(assert (and (>= g1 0) (>= g2 0) (>= g3 0) (>= p 0)))
(assert (not (= (+ (+ (+ (a1 g1 p) (a2 g1 g2 p)) (a3 g1 g2 g3 p)) (r3 g1 g2 g3 p)) p)))
(check-sat)
(pop)

; Claim 3: the total applied never exceeds the payment.
(push)
(declare-const g1 Int)
(declare-const g2 Int)
(declare-const g3 Int)
(declare-const p Int)
(assert (and (>= g1 0) (>= g2 0) (>= g3 0) (>= p 0)))
(assert (not (<= (+ (+ (a1 g1 p) (a2 g1 g2 p)) (a3 g1 g2 g3 p)) p)))
(check-sat)
(pop)

; Claim 4: the unapplied remainder is exactly the payment above the total gross.
(push)
(declare-const g1 Int)
(declare-const g2 Int)
(declare-const g3 Int)
(declare-const p Int)
(assert (and (>= g1 0) (>= g2 0) (>= g3 0) (>= p 0)))
(assert (not (= (r3 g1 g2 g3 p) (- p (mn p (+ (+ g1 g2) g3))))))
(check-sat)
(pop)

; Claim 5: each invoice's outstanding balance is gross minus paid, and stays non-negative;
; the outstanding total equals total gross minus total applied.
(push)
(declare-const g1 Int)
(declare-const g2 Int)
(declare-const g3 Int)
(declare-const p Int)
(assert (and (>= g1 0) (>= g2 0) (>= g3 0) (>= p 0)))
(assert (not (and
  (>= (- g1 (a1 g1 p)) 0)
  (>= (- g2 (a2 g1 g2 p)) 0)
  (>= (- g3 (a3 g1 g2 g3 p)) 0)
  (= (+ (+ (- g1 (a1 g1 p)) (- g2 (a2 g1 g2 p))) (- g3 (a3 g1 g2 g3 p)))
     (- (+ (+ g1 g2) g3) (+ (+ (a1 g1 p) (a2 g1 g2 p)) (a3 g1 g2 g3 p)))))))
(check-sat)
(pop)

; Claim 6: two successive payments on one invoice keep the settled amount inside the gross
; and never lose the first payment: paid_after >= paid_before.
(define-fun pay ((paid Int) (g Int) (n Int)) Int (+ paid (mn (- g paid) n)))
(push)
(declare-const g Int)
(declare-const p Int)
(declare-const q Int)
(assert (and (>= g 0) (>= p 0) (>= q 0)))
(assert (not (and (>= (pay (mn g p) g q) 0)
                  (<= (pay (mn g p) g q) g)
                  (>= (pay (mn g p) g q) (mn g p)))))
(check-sat)
(pop)
