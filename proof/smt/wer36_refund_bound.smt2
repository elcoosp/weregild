; INV-id: WER-36
; Settlement refund bounds for one invoice (minor units, integers).
; A settled invoice has gross g >= 0 and paid p with 0 <= p <= g; its outstanding balance
; is o = g - p. A refund amount a with 0 < a <= p sets paid' = p - a and outstanding'
; = g - paid'. The refund preconditions are satisfiable (e.g. g = 10, p = 4, a = 1).
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_LIA)
(set-option :random-seed 0)

(define-fun refunded ((paid Int) (amount Int)) Int (- paid amount))
(define-fun owe ((gross Int) (paid Int)) Int (- gross paid))

; Claim 1: the refunded state keeps conservation: gross = paid' + outstanding'.
(push)
(declare-const g Int)
(declare-const p Int)
(declare-const a Int)
(assert (and (>= g 0) (>= p 0) (<= p g) (> a 0) (<= a p)))
(assert (not (= g (+ (refunded p a) (owe g (refunded p a))))))
(check-sat)
(pop)

; Claim 2: the refund bound: the refunded paid amount stays inside [0, gross].
(push)
(declare-const g Int)
(declare-const p Int)
(declare-const a Int)
(assert (and (>= g 0) (>= p 0) (<= p g) (> a 0) (<= a p)))
(assert (not (and (>= (refunded p a) 0) (<= (refunded p a) g))))
(check-sat)
(pop)

; Claim 3: paid strictly decreases: paid' = paid - amount < paid.
(push)
(declare-const p Int)
(declare-const a Int)
(assert (and (>= p 0) (> a 0) (<= a p)))
(assert (not (< (refunded p a) p)))
(check-sat)
(pop)

; Claim 4: an over-refund (amount > paid) has no valid post-state with paid' >= 0 and
; outstanding' = gross - paid' — the guard `amount <= paid` is load-bearing.
(push)
(declare-const g Int)
(declare-const p Int)
(declare-const a Int)
(assert (and (>= g 0) (>= p 0) (<= p g) (> a p)))
(assert (and (>= (refunded p a) 0)
             (= (owe g (refunded p a)) (- g (refunded p a)))))
(check-sat)
(pop)
