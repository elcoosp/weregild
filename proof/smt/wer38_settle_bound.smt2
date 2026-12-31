; INV-id: WER-38
; Fee settlement and refund bounds for one invoice (minor units, integers).
; A payment p > 0 carries a fee f (0 <= f < p, the rounded basis-point fee); the net
; n = p - f is applied to an invoice of gross g >= 0, so paid' = min(g, n) and
; outstanding' = g - paid'. A refund r (0 < r <= paid') lowers paid'' = paid' - r.
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_LIA)
(set-option :random-seed 0)

(define-fun apply ((g Int) (n Int)) Int (ite (< n g) n g))
(define-fun owe ((g Int) (paid Int)) Int (- g paid))
(define-fun refund ((paid Int) (r Int)) Int (- paid r))

; Claim 1: a settled balance stays inside [0, gross] and conservation holds.
(push)
(declare-const g Int)
(declare-const p Int)
(declare-const f Int)
(assert (and (>= g 0) (> p 0) (>= f 0) (< f p)))
(assert (not (and (>= (apply g (- p f)) 0)
                  (<= (apply g (- p f)) g)
                  (>= (owe g (apply g (- p f))) 0)
                  (= (+ (apply g (- p f)) (owe g (apply g (- p f)))) g))))
(check-sat)
(pop)

; Claim 2: the applied amount never exceeds the gross and never exceeds the net.
(push)
(declare-const g Int)
(declare-const p Int)
(declare-const f Int)
(assert (and (>= g 0) (> p 0) (>= f 0) (< f p)))
(assert (not (and (<= (apply g (- p f)) g) (<= (apply g (- p f)) (- p f)))))
(check-sat)
(pop)

; Claim 3: a second payment on the same invoice keeps paid inside [0, gross].
(push)
(declare-const g Int)
(declare-const paid Int)
(declare-const n2 Int)
(assert (and (>= g 0) (>= paid 0) (<= paid g) (> n2 0)))
(assert (not (and (>= (apply g (+ paid n2)) 0) (<= (apply g (+ paid n2)) g))))
(check-sat)
(pop)

; Claim 4: a refund of at most the paid amount never goes negative and re-opens the
; outstanding balance by exactly the refunded amount.
(push)
(declare-const g Int)
(declare-const paid Int)
(declare-const r Int)
(assert (and (>= g 0) (>= paid 0) (<= paid g) (> r 0) (<= r paid)))
(assert (not (and (>= (refund paid r) 0)
                  (<= (refund paid r) g)
                  (= (owe g (refund paid r)) (+ (owe g paid) r)))))
(check-sat)
(pop)

; Claim 5: a refund larger than the paid amount is outside the accepted domain, so the
; settled amount would have to go negative — the guard `r <= paid` is load-bearing.
(push)
(declare-const paid Int)
(declare-const r Int)
(assert (and (>= paid 0) (> r paid)))
(assert (not (< (refund paid r) 0)))
(check-sat)
(pop)
