; INV-id: WER-40
; Accounts-receivable ageing (minor units, integers), model of weregild/aging.blood.
; Three symbolic items i = 0,1,2 with gross g_i >= 0 and paid p_i with 0 <= p_i <= g_i;
; each item's outstanding is o_i = g_i - p_i. Each item carries explicit bucket
; indicators b_i0..b_i4 in {0,1} summing to 1 (one bucket per item), and a per-bucket
; contribution c_ij with c_ij = o_i when b_ij = 1 and c_ij = 0 otherwise. Bucket totals
; are t_j = c_0j + c_1j + c_2j and total_minor = o_0 + o_1 + o_2.
; Bucket thresholds are the total function bucket(d) = 0 for d <= 0, 1 for 1..30,
; 2 for 31..60, 3 for 61..90 and 4 for d >= 91 (bucket 4 is "90+").
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_LIA)
(set-option :random-seed 0)

(define-fun owe ((g Int) (p Int)) Int (- g p))
(define-fun bucket ((d Int)) Int (ite (<= d 0) 0 (ite (<= d 30) 1 (ite (<= d 60) 2 (ite (<= d 90) 3 4)))))
(define-fun inrange ((r Int) (d Int)) Bool
  (ite (= r 0) (<= d 0)
    (ite (= r 1) (and (> d 0) (<= d 30))
      (ite (= r 2) (and (> d 30) (<= d 60))
        (ite (= r 3) (and (> d 60) (<= d 90))
          (and (> d 90)))))))
(define-fun bsel ((b0 Int) (b1 Int) (b2 Int) (b3 Int) (b4 Int) (k Int)) Int
  (ite (= k 0) b0 (ite (= k 1) b1 (ite (= k 2) b2 (ite (= k 3) b3 b4)))))
(define-fun obj ((b0 Int) (b1 Int) (b2 Int) (b3 Int) (b4 Int) (k Int) (o Int)) Int
  (ite (= (bsel b0 b1 b2 b3 b4 k) 1) o 0))
(define-fun bsum ((b0 Int) (b1 Int) (b2 Int) (b3 Int) (b4 Int)) Int
  (+ (+ (+ (+ b0 b1) b2) b3) b4))

; Claim 1: the five bucket totals sum to total_minor (bucket-sum conservation).
(push)
(declare-const g0 Int) (declare-const p0 Int)
(declare-const g1 Int) (declare-const p1 Int)
(declare-const g2 Int) (declare-const p2 Int)
(declare-const b00 Int) (declare-const b01 Int) (declare-const b02 Int) (declare-const b03 Int) (declare-const b04 Int)
(declare-const b10 Int) (declare-const b11 Int) (declare-const b12 Int) (declare-const b13 Int) (declare-const b14 Int)
(declare-const b20 Int) (declare-const b21 Int) (declare-const b22 Int) (declare-const b23 Int) (declare-const b24 Int)
(declare-const c00 Int) (declare-const c01 Int) (declare-const c02 Int) (declare-const c03 Int) (declare-const c04 Int)
(declare-const c10 Int) (declare-const c11 Int) (declare-const c12 Int) (declare-const c13 Int) (declare-const c14 Int)
(declare-const c20 Int) (declare-const c21 Int) (declare-const c22 Int) (declare-const c23 Int) (declare-const c24 Int)
(assert (and (>= g0 0) (>= p0 0) (<= p0 g0) (>= g1 0) (>= p1 0) (<= p1 g1) (>= g2 0) (>= p2 0) (<= p2 g2)))
(assert (and (>= b00 0) (<= b00 1) (>= b01 0) (<= b01 1) (>= b02 0) (<= b02 1) (>= b03 0) (<= b03 1) (>= b04 0) (<= b04 1) (= (bsum b00 b01 b02 b03 b04) 1)))
(assert (and (>= b10 0) (<= b10 1) (>= b11 0) (<= b11 1) (>= b12 0) (<= b12 1) (>= b13 0) (<= b13 1) (>= b14 0) (<= b14 1) (= (bsum b10 b11 b12 b13 b14) 1)))
(assert (and (>= b20 0) (<= b20 1) (>= b21 0) (<= b21 1) (>= b22 0) (<= b22 1) (>= b23 0) (<= b23 1) (>= b24 0) (<= b24 1) (= (bsum b20 b21 b22 b23 b24) 1)))
(assert (and (= c00 (obj b00 b01 b02 b03 b04 0 (owe g0 p0))) (= c01 (obj b00 b01 b02 b03 b04 1 (owe g0 p0))) (= c02 (obj b00 b01 b02 b03 b04 2 (owe g0 p0))) (= c03 (obj b00 b01 b02 b03 b04 3 (owe g0 p0))) (= c04 (obj b00 b01 b02 b03 b04 4 (owe g0 p0)))))
(assert (and (= c10 (obj b10 b11 b12 b13 b14 0 (owe g1 p1))) (= c11 (obj b10 b11 b12 b13 b14 1 (owe g1 p1))) (= c12 (obj b10 b11 b12 b13 b14 2 (owe g1 p1))) (= c13 (obj b10 b11 b12 b13 b14 3 (owe g1 p1))) (= c14 (obj b10 b11 b12 b13 b14 4 (owe g1 p1)))))
(assert (and (= c20 (obj b20 b21 b22 b23 b24 0 (owe g2 p2))) (= c21 (obj b20 b21 b22 b23 b24 1 (owe g2 p2))) (= c22 (obj b20 b21 b22 b23 b24 2 (owe g2 p2))) (= c23 (obj b20 b21 b22 b23 b24 3 (owe g2 p2))) (= c24 (obj b20 b21 b22 b23 b24 4 (owe g2 p2)))))
(define-fun t0 () Int (+ (+ c00 c10) c20))
(define-fun t1 () Int (+ (+ c01 c11) c21))
(define-fun t2 () Int (+ (+ c02 c12) c22))
(define-fun t3 () Int (+ (+ c03 c13) c23))
(define-fun t4 () Int (+ (+ c04 c14) c24))
(define-fun total () Int (+ (+ (owe g0 p0) (owe g1 p1)) (owe g2 p2)))
(assert (not (= (+ (+ (+ (+ t0 t1) t2) t3) t4) total)))
(check-sat)
(pop)

; Claim 2: a bucket's outstanding is exactly the sum of the outstandings of the items
; assigned to it, for a symbolic bucket index k in 0..4.
(push)
(declare-const g0 Int) (declare-const p0 Int)
(declare-const g1 Int) (declare-const p1 Int)
(declare-const g2 Int) (declare-const p2 Int)
(declare-const b00 Int) (declare-const b01 Int) (declare-const b02 Int) (declare-const b03 Int) (declare-const b04 Int)
(declare-const b10 Int) (declare-const b11 Int) (declare-const b12 Int) (declare-const b13 Int) (declare-const b14 Int)
(declare-const b20 Int) (declare-const b21 Int) (declare-const b22 Int) (declare-const b23 Int) (declare-const b24 Int)
(declare-const c00 Int) (declare-const c01 Int) (declare-const c02 Int) (declare-const c03 Int) (declare-const c04 Int)
(declare-const c10 Int) (declare-const c11 Int) (declare-const c12 Int) (declare-const c13 Int) (declare-const c14 Int)
(declare-const c20 Int) (declare-const c21 Int) (declare-const c22 Int) (declare-const c23 Int) (declare-const c24 Int)
(declare-const k Int)
(assert (and (>= g0 0) (>= p0 0) (<= p0 g0) (>= g1 0) (>= p1 0) (<= p1 g1) (>= g2 0) (>= p2 0) (<= p2 g2)))
(assert (and (>= b00 0) (<= b00 1) (>= b01 0) (<= b01 1) (>= b02 0) (<= b02 1) (>= b03 0) (<= b03 1) (>= b04 0) (<= b04 1) (= (bsum b00 b01 b02 b03 b04) 1)))
(assert (and (>= b10 0) (<= b10 1) (>= b11 0) (<= b11 1) (>= b12 0) (<= b12 1) (>= b13 0) (<= b13 1) (>= b14 0) (<= b14 1) (= (bsum b10 b11 b12 b13 b14) 1)))
(assert (and (>= b20 0) (<= b20 1) (>= b21 0) (<= b21 1) (>= b22 0) (<= b22 1) (>= b23 0) (<= b23 1) (>= b24 0) (<= b24 1) (= (bsum b20 b21 b22 b23 b24) 1)))
(assert (and (= c00 (obj b00 b01 b02 b03 b04 0 (owe g0 p0))) (= c01 (obj b00 b01 b02 b03 b04 1 (owe g0 p0))) (= c02 (obj b00 b01 b02 b03 b04 2 (owe g0 p0))) (= c03 (obj b00 b01 b02 b03 b04 3 (owe g0 p0))) (= c04 (obj b00 b01 b02 b03 b04 4 (owe g0 p0)))))
(assert (and (= c10 (obj b10 b11 b12 b13 b14 0 (owe g1 p1))) (= c11 (obj b10 b11 b12 b13 b14 1 (owe g1 p1))) (= c12 (obj b10 b11 b12 b13 b14 2 (owe g1 p1))) (= c13 (obj b10 b11 b12 b13 b14 3 (owe g1 p1))) (= c14 (obj b10 b11 b12 b13 b14 4 (owe g1 p1)))))
(assert (and (= c20 (obj b20 b21 b22 b23 b24 0 (owe g2 p2))) (= c21 (obj b20 b21 b22 b23 b24 1 (owe g2 p2))) (= c22 (obj b20 b21 b22 b23 b24 2 (owe g2 p2))) (= c23 (obj b20 b21 b22 b23 b24 3 (owe g2 p2))) (= c24 (obj b20 b21 b22 b23 b24 4 (owe g2 p2)))))
(define-fun t0 () Int (+ (+ c00 c10) c20))
(define-fun t1 () Int (+ (+ c01 c11) c21))
(define-fun t2 () Int (+ (+ c02 c12) c22))
(define-fun t3 () Int (+ (+ c03 c13) c23))
(define-fun t4 () Int (+ (+ c04 c14) c24))
(define-fun tk () Int (ite (= k 0) t0 (ite (= k 1) t1 (ite (= k 2) t2 (ite (= k 3) t3 t4)))))
(define-fun assigned () Int
  (+ (+ (obj b00 b01 b02 b03 b04 k (owe g0 p0))
        (obj b10 b11 b12 b13 b14 k (owe g1 p1)))
     (obj b20 b21 b22 b23 b24 k (owe g2 p2))))
(assert (and (>= k 0) (<= k 4)))
(assert (not (= tk assigned)))
(check-sat)
(pop)

; Claim 3: under 0 <= paid <= gross, every item's outstanding is non-negative.
(push)
(declare-const g0 Int) (declare-const p0 Int)
(declare-const g1 Int) (declare-const p1 Int)
(declare-const g2 Int) (declare-const p2 Int)
(assert (and (>= g0 0) (>= p0 0) (<= p0 g0) (>= g1 0) (>= p1 0) (<= p1 g1) (>= g2 0) (>= p2 0) (<= p2 g2)))
(assert (not (and (>= (owe g0 p0) 0) (>= (owe g1 p1) 0) (>= (owe g2 p2) 0))))
(check-sat)
(pop)

; Claim 4: the bucket thresholds form a partition of the integers: for every day count d,
; bucket(d) is one of 0..4 and equals exactly the range predicate it names.
(push)
(declare-const d Int)
(assert (not (and (>= (bucket d) 0) (<= (bucket d) 4)
                  (= (= (bucket d) 0) (inrange 0 d))
                  (= (= (bucket d) 1) (inrange 1 d))
                  (= (= (bucket d) 2) (inrange 2 d))
                  (= (= (bucket d) 3) (inrange 3 d))
                  (= (= (bucket d) 4) (inrange 4 d)))))
(check-sat)
(pop)

; Claim 5: an item placed in the 90+ bucket (index 4) has at least 91 days past due, and
; conversely any day count >= 91 lands in the 90+ bucket.
(push)
(declare-const d Int)
(assert (not (and (=> (= (bucket d) 4) (>= d 91))
                  (=> (>= d 91) (= (bucket d) 4)))))
(check-sat)
(pop)

; Claim 6: every item's outstanding is split across the five buckets without loss or
; duplication: the five contributions of an item sum to its outstanding and are all
; non-negative (exactly one bucket receives it).
(push)
(declare-const g0 Int) (declare-const p0 Int)
(declare-const b00 Int) (declare-const b01 Int) (declare-const b02 Int) (declare-const b03 Int) (declare-const b04 Int)
(declare-const c00 Int) (declare-const c01 Int) (declare-const c02 Int) (declare-const c03 Int) (declare-const c04 Int)
(assert (and (>= g0 0) (>= p0 0) (<= p0 g0)))
(assert (and (>= b00 0) (<= b00 1) (>= b01 0) (<= b01 1) (>= b02 0) (<= b02 1) (>= b03 0) (<= b03 1) (>= b04 0) (<= b04 1) (= (bsum b00 b01 b02 b03 b04) 1)))
(assert (and (= c00 (obj b00 b01 b02 b03 b04 0 (owe g0 p0))) (= c01 (obj b00 b01 b02 b03 b04 1 (owe g0 p0))) (= c02 (obj b00 b01 b02 b03 b04 2 (owe g0 p0))) (= c03 (obj b00 b01 b02 b03 b04 3 (owe g0 p0))) (= c04 (obj b00 b01 b02 b03 b04 4 (owe g0 p0)))))
(assert (not (and (>= c00 0) (>= c01 0) (>= c02 0) (>= c03 0) (>= c04 0)
                  (= (+ (+ (+ (+ c00 c01) c02) c03) c04) (owe g0 p0)))))
(check-sat)
(pop)
