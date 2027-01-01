; INV-id: WER-38
; Fee split rule of reconcile.settle_fees (minor units, integers).
; A payment's fee F >= 0 is split across the k = 3 settlements it was applied to, in
; application order, on the applied net amounts a1, a2, a3 >= 0 with A = a1 + a2 + a3 > 0:
; share_i = floor(F * a_i / A), modelled without a division operator by the Euclidean
; rule F * a_i = A * q_i + r_i with 0 <= r_i < A for i = 1, 2, 3, and the leftover
; L = F - q1 - q2 - q3 is handed one minor unit each to the first L settlements.
; The accepted domain has A > 0: a payment applied to no settlement records no fee, and
; the implementation guards the split with applied_total > 0 (Claim 4).
; The preconditions are satisfiable (e.g. a1 = 6000, a2 = 3710, a3 = 0, A = 9710,
; F = 290 gives q = (179, 110, 0), r = (4930, 7900, 0), L = 1).
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_NIA)
(set-option :random-seed 0)

; Claim 1: the shares never exceed the fee: their sum is at most F and so is each
; share, and the leftover count is non-negative.
(push)
(declare-const a1 Int)
(declare-const a2 Int)
(declare-const a3 Int)
(declare-const A Int)
(declare-const F Int)
(declare-const q1 Int)
(declare-const q2 Int)
(declare-const q3 Int)
(declare-const r1 Int)
(declare-const r2 Int)
(declare-const r3 Int)
(assert (and (>= a1 0) (>= a2 0) (>= a3 0) (= A (+ a1 a2 a3)) (> A 0) (>= F 0)
             (= (* F a1) (+ (* A q1) r1)) (>= r1 0) (< r1 A)
             (= (* F a2) (+ (* A q2) r2)) (>= r2 0) (< r2 A)
             (= (* F a3) (+ (* A q3) r3)) (>= r3 0) (< r3 A)))
(assert (not (and (<= (+ q1 q2 q3) F)
                  (<= q1 F) (<= q2 F) (<= q3 F)
                  (>= (- F (+ q1 q2 q3)) 0))))
(check-sat)
(pop)

; Claim 2: the leftover rule closes the sum exactly. L = F - q1 - q2 - q3 satisfies
; 0 <= L < 3 and A * L = r1 + r2 + r3, so adding one minor unit to each of the first L
; settlements (e_i = 1 iff L >= i) raises the shares to a sum of exactly F.
(push)
(declare-const a1 Int)
(declare-const a2 Int)
(declare-const a3 Int)
(declare-const A Int)
(declare-const F Int)
(declare-const q1 Int)
(declare-const q2 Int)
(declare-const q3 Int)
(declare-const r1 Int)
(declare-const r2 Int)
(declare-const r3 Int)
(assert (and (>= a1 0) (>= a2 0) (>= a3 0) (= A (+ a1 a2 a3)) (> A 0) (>= F 0)
             (= (* F a1) (+ (* A q1) r1)) (>= r1 0) (< r1 A)
             (= (* F a2) (+ (* A q2) r2)) (>= r2 0) (< r2 A)
             (= (* F a3) (+ (* A q3) r3)) (>= r3 0) (< r3 A)))
(assert (not (let ((L (- F (+ q1 q2 q3))))
               (let ((e1 (ite (>= L 1) 1 0))
                     (e2 (ite (>= L 2) 1 0))
                     (e3 (ite (>= L 3) 1 0)))
                 (and (>= L 0) (< L 3)
                      (= (* A L) (+ r1 r2 r3))
                      (<= e1 1) (<= e2 1) (<= e3 1)
                      (= (+ e1 e2 e3) L)
                      (= (+ (+ q1 e1) (+ q2 e2) (+ q3 e3)) F))))))
(check-sat)
(pop)

; Claim 3: every share is non-negative, and a zero applied amount gets a zero share
; while A > 0.
(push)
(declare-const a1 Int)
(declare-const a2 Int)
(declare-const a3 Int)
(declare-const A Int)
(declare-const F Int)
(declare-const q1 Int)
(declare-const q2 Int)
(declare-const q3 Int)
(declare-const r1 Int)
(declare-const r2 Int)
(declare-const r3 Int)
(assert (and (>= a1 0) (>= a2 0) (>= a3 0) (= A (+ a1 a2 a3)) (> A 0) (>= F 0)
             (= (* F a1) (+ (* A q1) r1)) (>= r1 0) (< r1 A)
             (= (* F a2) (+ (* A q2) r2)) (>= r2 0) (< r2 A)
             (= (* F a3) (+ (* A q3) r3)) (>= r3 0) (< r3 A)))
(assert (not (and (>= q1 0) (>= q2 0) (>= q3 0)
                  (=> (= a1 0) (= q1 0))
                  (=> (= a2 0) (= q2 0))
                  (=> (= a3 0) (= q3 0)))))
(check-sat)
(pop)

; Claim 4: the split rule forces A > 0. With A = 0 the remainder bounds 0 <= r_i < A
; have no solution, so the rule is undefined there and the implementation's
; applied_total > 0 guard is required (a payment applied to no settlement records no
; fee). Any model of the rule therefore has A > 0.
(push)
(declare-const a1 Int)
(declare-const a2 Int)
(declare-const a3 Int)
(declare-const A Int)
(declare-const F Int)
(declare-const q1 Int)
(declare-const q2 Int)
(declare-const q3 Int)
(declare-const r1 Int)
(declare-const r2 Int)
(declare-const r3 Int)
(assert (and (>= a1 0) (>= a2 0) (>= a3 0) (= A (+ a1 a2 a3)) (>= F 0)
             (= (* F a1) (+ (* A q1) r1)) (>= r1 0) (< r1 A)
             (= (* F a2) (+ (* A q2) r2)) (>= r2 0) (< r2 A)
             (= (* F a3) (+ (* A q3) r3)) (>= r3 0) (< r3 A)))
(assert (not (> A 0)))
(check-sat)
(pop)

; Claim 5: the single-minor case on a split payment. With F = 1 and every applied
; amount strictly below A (the payment is split over at least two settlements), all
; three shares are zero and the leftover count is L = 1, so the leftover rule puts the
; one minor unit on the first settlement only: closed shares (1, 0, 0).
(push)
(declare-const a1 Int)
(declare-const a2 Int)
(declare-const a3 Int)
(declare-const A Int)
(declare-const q1 Int)
(declare-const q2 Int)
(declare-const q3 Int)
(declare-const r1 Int)
(declare-const r2 Int)
(declare-const r3 Int)
(assert (and (>= a1 0) (>= a2 0) (>= a3 0) (= A (+ a1 a2 a3)) (> A 0)
             (< a1 A) (< a2 A) (< a3 A)
             (= a1 (+ (* A q1) r1)) (>= r1 0) (< r1 A)
             (= a2 (+ (* A q2) r2)) (>= r2 0) (< r2 A)
             (= a3 (+ (* A q3) r3)) (>= r3 0) (< r3 A)))
(assert (not (and (= q1 0) (= q2 0) (= q3 0)
                  (= (- 1 (+ q1 q2 q3)) 1)
                  (= (+ (+ q1 1) q2) 1)
                  (= (+ (+ q1 1) (+ q2 0) (+ q3 0)) 1))))
(check-sat)
(pop)

; Claim 6: the single-minor case on a single settlement. With F = 1 and one applied
; amount equal to the whole A (a1 = A, a2 = a3 = 0), its share is already the whole
; fee: q1 = 1, q2 = q3 = 0 and the leftover count is L = 0 (no minor is handed out).
(push)
(declare-const a1 Int)
(declare-const a2 Int)
(declare-const a3 Int)
(declare-const A Int)
(declare-const q1 Int)
(declare-const q2 Int)
(declare-const q3 Int)
(declare-const r1 Int)
(declare-const r2 Int)
(declare-const r3 Int)
(assert (and (>= a1 0) (>= a2 0) (>= a3 0) (= A (+ a1 a2 a3)) (> A 0) (= a1 A)
             (= a1 (+ (* A q1) r1)) (>= r1 0) (< r1 A)
             (= a2 (+ (* A q2) r2)) (>= r2 0) (< r2 A)
             (= a3 (+ (* A q3) r3)) (>= r3 0) (< r3 A)))
(assert (not (and (= q1 1) (= q2 0) (= q3 0)
                  (= (- 1 (+ q1 q2 q3)) 0))))
(check-sat)
(pop)
