; INV-id: WER-22
; Invoice numbering: counter starts at 0; every next_number call increments it
; by exactly 1 (unbounded integer counter); formatting is PREFIX- followed by
; a zero-padded six-digit body.
; Unbounded integer arithmetic (QF_LIA); the bounded 0..12 format injectivity
; check models the six zero-padded digits p1..p6 as integers rather than a
; solver string theory, so the proof stays deterministic and fast.
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_LIA)
(set-option :random-seed 0)

(define-fun next_seq ((s Int)) Int (+ s 1))

; seq(k): counter value after k calls, starting from 0.
(define-fun seq ((k Int)) Int k)

; Six-digit zero-padded body of InvoiceBook.next_number for 0..999:
;   0..9     -> 0 0 0 0 0 n
;   10..99   -> 0 0 0 0 (n/10) (n%10)
;   100..999 -> 0 0 0 (n/100) ((n/10)%10) (n%10)
(define-fun p1 ((n Int)) Int 0)
(define-fun p2 ((n Int)) Int 0)
(define-fun p3 ((n Int)) Int 0)
(define-fun p4 ((n Int)) Int (ite (< n 100) 0 (div n 100)))
(define-fun p5 ((n Int)) Int (ite (< n 10) 0 (mod (div n 10) 10)))
(define-fun p6 ((n Int)) Int (mod n 10))

; Claim 1: next_number is strictly increasing (strictly greater than old seq).
(push)
(declare-const s Int)
(assert (>= s 0))
(assert (not (> (next_seq s) s)))
(check-sat)
(pop)

; Claim 2: gap-free: the increment is exactly 1.
(push)
(declare-const s Int)
(assert (>= s 0))
(assert (not (= (- (next_seq s) s) 1)))
(check-sat)
(pop)

; Claim 3: the unbounded sequence is strictly increasing and gap-free:
; for any 0 <= a < b, seq(b) - seq(a) = b - a > 0.
(push)
(declare-const a Int)
(declare-const b Int)
(assert (and (>= a 0) (< a b)))
(assert (or (not (= (- (seq b) (seq a)) (- b a)))
            (not (> (seq b) (seq a)))))
(check-sat)
(pop)

; Claim 4: formatting is injective on 0..12: 0 <= a < b <= 12 => the
; six-digit rendered bodies differ in at least one digit position.
(push)
(declare-const a Int)
(declare-const b Int)
(assert (and (>= a 0) (< a b) (<= b 12)))
(assert (and
  (= (p1 a) (p1 b))
  (= (p2 a) (p2 b))
  (= (p3 a) (p3 b))
  (= (p4 a) (p4 b))
  (= (p5 a) (p5 b))
  (= (p6 a) (p6 b))))
(check-sat)
(pop)

; Claim 5: rendered digits for 1..12 match the kernel test expectations
; (weregild/invoice_edge_tests.blood: INV-000001 .. INV-000012).
(push)
(assert (not (and
  (= (p4 1) 0) (= (p5 1) 0) (= (p6 1) 1)
  (= (p4 2) 0) (= (p5 2) 0) (= (p6 2) 2)
  (= (p4 3) 0) (= (p5 3) 0) (= (p6 3) 3)
  (= (p4 4) 0) (= (p5 4) 0) (= (p6 4) 4)
  (= (p4 5) 0) (= (p5 5) 0) (= (p6 5) 5)
  (= (p4 6) 0) (= (p5 6) 0) (= (p6 6) 6)
  (= (p4 7) 0) (= (p5 7) 0) (= (p6 7) 7)
  (= (p4 8) 0) (= (p5 8) 0) (= (p6 8) 8)
  (= (p4 9) 0) (= (p5 9) 0) (= (p6 9) 9)
  (= (p4 10) 0) (= (p5 10) 1) (= (p6 10) 0)
  (= (p4 11) 0) (= (p5 11) 1) (= (p6 11) 1)
  (= (p4 12) 0) (= (p5 12) 1) (= (p6 12) 2))))
(check-sat)
(pop)

; Claim 6: the zero-padded body is always exactly six digits on 0..12,
; and the first call starts at PREFIX-000001 (seq starts at 0 + 1).
(push)
(declare-const n Int)
(assert (and (>= n 0) (<= n 12)))
(assert (or
  (not (and (>= (p1 n) 0) (<= (p1 n) 9)))
  (not (and (>= (p2 n) 0) (<= (p2 n) 9)))
  (not (and (>= (p3 n) 0) (<= (p3 n) 9)))
  (not (and (>= (p4 n) 0) (<= (p4 n) 9)))
  (not (and (>= (p5 n) 0) (<= (p5 n) 9)))
  (not (and (>= (p6 n) 0) (<= (p6 n) 9)))
  (not (= (seq 1) (next_seq 0)))
  (not (= (seq 1) 1))))
(check-sat)
(pop)
