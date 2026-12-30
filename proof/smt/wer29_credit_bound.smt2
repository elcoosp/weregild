; INV-id: WER-29
; Credit note conservation and over-credit bound.
; Model in minor units (integers): a credit note has lines with net n_i and tax t_i;
; subtotal = sum n_i, tax = sum t_i, total = subtotal + tax. A ledger holds for one
; invoice its gross cap G and the cumulative credited c, with 0 <= c <= G. apply() accepts
; a note of total n only when n > 0 and c + n <= G; otherwise it refuses and leaves c
; unchanged. Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_LIA)
(set-option :random-seed 0)

; One-line and three-line totals (the conservation shape WER-01 proves for invoices).
(define-fun total3 ((n0 Int) (n1 Int) (n2 Int) (t0 Int) (t1 Int) (t2 Int)) Int
  (+ (+ (+ n0 n1 n2) (+ t0 t1 t2)) 0))
(define-fun sub3 ((n0 Int) (n1 Int) (n2 Int)) Int (+ (+ n0 n1) n2))
(define-fun tax3 ((t0 Int) (t1 Int) (t2 Int)) Int (+ (+ t0 t1) t2))

; Ledger transition: accepted credit.
(define-fun acc ((c Int) (n Int) (g Int)) Int (ite (and (> n 0) (<= (+ c n) g)) (+ c n) c))

; Claim 1: conservation shape: the note total equals subtotal + tax.
(push)
(declare-const n0 Int)
(declare-const n1 Int)
(declare-const n2 Int)
(declare-const t0 Int)
(declare-const t1 Int)
(declare-const t2 Int)
(assert (and (>= n0 0) (>= n1 0) (>= n2 0) (>= t0 0) (>= t1 0) (>= t2 0)))
(assert (not (= (total3 n0 n1 n2 t0 t1 t2) (+ (sub3 n0 n1 n2) (tax3 t0 t1 t2)))))
(check-sat)
(pop)

; Claim 2: an accepted credit never pushes the credited total above the invoice gross.
(push)
(declare-const c Int)
(declare-const n Int)
(declare-const g Int)
(assert (and (>= c 0) (<= c g) (> n 0) (<= (+ c n) g)))
(assert (not (and (>= (acc c n g) 0) (<= (acc c n g) g))))
(check-sat)
(pop)

; Claim 3: an over-credit is refused: when c + n > g the credited total stays c.
(push)
(declare-const c Int)
(declare-const n Int)
(declare-const g Int)
(assert (and (>= c 0) (<= c g) (> n 0) (> (+ c n) g)))
(assert (not (= (acc c n g) c)))
(check-sat)
(pop)

; Claim 4: an accepted credit is strictly monotone: the credited total grows by n > 0.
(push)
(declare-const c Int)
(declare-const n Int)
(declare-const g Int)
(assert (and (>= c 0) (<= c g) (> n 0) (<= (+ c n) g)))
(assert (not (> (acc c n g) c)))
(check-sat)
(pop)

; Claim 5: induction: from any c with 0 <= c <= g, after any number k <= 8 of
; accepted credits the credited total stays within [0, g].
(define-fun acc_k ((c Int) (n0 Int) (n1 Int) (n2 Int) (n3 Int) (n4 Int) (n5 Int) (n6 Int) (n7 Int) (g Int)) Int
  (acc (acc (acc (acc (acc (acc (acc (acc c n0 g) n1 g) n2 g) n3 g) n4 g) n5 g) n6 g) n7 g))
(push)
(declare-const c Int)
(declare-const g Int)
(declare-const n0 Int)
(declare-const n1 Int)
(declare-const n2 Int)
(declare-const n3 Int)
(declare-const n4 Int)
(declare-const n5 Int)
(declare-const n6 Int)
(declare-const n7 Int)
(assert (and (>= c 0) (<= c g)
             (> n0 0) (> n1 0) (> n2 0) (> n3 0)
             (> n4 0) (> n5 0) (> n6 0) (> n7 0)))
(assert (not (and (>= (acc_k c n0 n1 n2 n3 n4 n5 n6 n7 g) 0)
                  (<= (acc_k c n0 n1 n2 n3 n4 n5 n6 n7 g) g))))
(check-sat)
(pop)

; Claim 6: from an empty ledger the first credit is accepted exactly when n <= g.
(push)
(declare-const n Int)
(declare-const g Int)
(assert (and (> n 0) (>= g 0)))
(assert (not (= (> (acc 0 n g) 0) (<= n g))))
(check-sat)
(pop)

; Claim 7: a note whose total is zero or negative changes nothing.
(push)
(declare-const c Int)
(declare-const g Int)
(declare-const n Int)
(assert (and (>= c 0) (<= c g) (<= n 0)))
(assert (not (= (acc c n g) c)))
(check-sat)
(pop)
