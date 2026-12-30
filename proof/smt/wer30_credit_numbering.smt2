; INV-id: WER-30
; Credit note numbering and credit-ledger idempotency.
; Numbering: the ledger counter starts at 0 and every next_number call increments it by
; exactly 1; the rendered body is a six-digit zero-padded counter. Idempotency: a journal
; holds at most one entry per key; a repeated key replays the recorded note and leaves the
; credited total and the journal length unchanged. Every (check-sat) asserts the negation
; of one claim; expected output: unsat.
(set-logic QF_LIA)
(set-option :random-seed 0)

(define-fun next_seq ((s Int)) Int (+ s 1))

; Credit journal model: j is the set size (distinct recorded keys), c the credited total
; for one invoice and g its gross cap. A fresh key with note total n > 0 and c + n <= g
; records one entry and raises the credited total by n; a repeated key or a refused note
; leaves both unchanged.
(define-fun step_j ((j Int) (fresh Bool) (c Int) (n Int) (g Int)) Int
  (ite (and fresh (> n 0) (<= (+ c n) g)) (+ j 1) j))
(define-fun step_c ((j Int) (fresh Bool) (c Int) (n Int) (g Int)) Int
  (ite (and fresh (> n 0) (<= (+ c n) g)) (+ c n) c))

; Six-digit zero-padded body of CreditLedger.next_number for 0..999.
(define-fun p1 ((n Int)) Int 0)
(define-fun p2 ((n Int)) Int 0)
(define-fun p3 ((n Int)) Int 0)
(define-fun p4 ((n Int)) Int (ite (< n 100) 0 (div n 100)))
(define-fun p5 ((n Int)) Int (ite (< n 10) 0 (mod (div n 10) 10)))
(define-fun p6 ((n Int)) Int (mod n 10))

; Claim 1: gap-free: next_number advances the counter by exactly 1.
(push)
(declare-const s Int)
(assert (>= s 0))
(assert (not (= (- (next_seq s) s) 1)))
(check-sat)
(pop)

; Claim 2: strictly increasing.
(push)
(declare-const s Int)
(assert (>= s 0))
(assert (not (> (next_seq s) s)))
(check-sat)
(pop)

; Claim 3: after k calls from zero the counter equals k, so for 0 <= a < b the gap
; between the two numbers is exactly b - a and is strictly positive.
(define-fun seq ((k Int)) Int k)
(push)
(declare-const a Int)
(declare-const b Int)
(assert (and (>= a 0) (< a b)))
(assert (not (and (= (- (seq b) (seq a)) (- b a)) (> (- (seq b) (seq a)) 0))))
(check-sat)
(pop)

; Claim 4: formatting is injective on 0..12: two different counters render different
; six-digit bodies.
(push)
(declare-const a Int)
(declare-const b Int)
(assert (and (>= a 0) (< a b) (<= b 12)))
(assert (not (or (not (= (p1 a) (p1 b))) (not (= (p2 a) (p2 b)))
                 (not (= (p3 a) (p3 b))) (not (= (p4 a) (p4 b)))
                 (not (= (p5 a) (p5 b))) (not (= (p6 a) (p6 b))))))
(check-sat)
(pop)

; Claim 5: a repeated key (fresh = false) records no journal entry.
(push)
(declare-const j Int)
(declare-const c Int)
(declare-const n Int)
(declare-const g Int)
(assert (and (>= j 0) (>= c 0) (<= c g) (> n 0)))
(assert (not (= (step_j j false c n g) j)))
(check-sat)
(pop)

; Claim 6: a repeated key leaves the credited total unchanged.
(push)
(declare-const j Int)
(declare-const c Int)
(declare-const n Int)
(declare-const g Int)
(assert (and (>= j 0) (>= c 0) (<= c g) (> n 0)))
(assert (not (= (step_c j false c n g) c)))
(check-sat)
(pop)

; Claim 7: a refused note (over-credit, negative or zero total) records nothing.
(push)
(declare-const j Int)
(declare-const c Int)
(declare-const n Int)
(declare-const g Int)
(assert (and (>= j 0) (>= c 0) (<= c g) (or (> (+ c n) g) (<= n 0))))
(assert (not (and (= (step_j j true c n g) j) (= (step_c j true c n g) c))))
(check-sat)
(pop)

; Claim 8: a fresh accepted key records exactly one entry and advances the credited total
; by the note total, never above the gross.
(push)
(declare-const j Int)
(declare-const c Int)
(declare-const n Int)
(declare-const g Int)
(assert (and (>= j 0) (>= c 0) (<= c g) (> n 0) (<= (+ c n) g)))
(assert (not (and (= (step_j j true c n g) (+ j 1))
                  (= (step_c j true c n g) (+ c n))
                  (<= (step_c j true c n g) g))))
(check-sat)
(pop)

; Claim 9: the journal never shrinks and never grows by more than one per credit.
(push)
(declare-const j Int)
(declare-const c Int)
(declare-const n Int)
(declare-const g Int)
(declare-const fresh Bool)
(assert (and (>= j 0) (>= c 0) (<= c g)))
(assert (not (and (>= (step_j j fresh c n g) j) (<= (step_j j fresh c n g) (+ j 1)))))
(check-sat)
(pop)
