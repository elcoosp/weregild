; INV-id: WER-27
; Money addition algebra on unbounded integer minor units plus the checked i64
; no-overflow boundary. Overflow is a separate declared failure (WER-09); the
; claims below state the algebra for in-range sums and the exact overflow edge.
; Domain: unbounded integers (QF_NIA); i64 range [-2^63, 2^63 - 1].
; Expected output for all negated claims: unsat.
(set-logic QF_NIA)
(set-option :random-seed 0)
(define-fun lo () Int (- 9223372036854775808))
(define-fun hi () Int 9223372036854775807)
(declare-const a Int)
(declare-const b Int)
(declare-const c Int)
; Claim 1: commutativity of exact integer addition.
(push)
(assert (not (= (+ a b) (+ b a))))
(check-sat)
(pop)
; Claim 2: associativity of exact integer addition.
(push)
(assert (not (= (+ (+ a b) c) (+ a (+ b c)))))
(check-sat)
(pop)
; Claim 3: zero identity.
(push)
(assert (not (= (+ a 0) a)))
(check-sat)
(pop)
; Claim 4: no-overflow case: if a+b is in i64 range then b+a is the same
; in-range value.
(push)
(assert (and (<= lo (+ a b)) (<= (+ a b) hi)))
(assert (not (and (<= lo (+ b a)) (<= (+ b a) hi) (= (+ b a) (+ a b)))))
(check-sat)
(pop)
; Claim 5: if both parenthesizations stay in range, they agree.
(push)
(assert (and (<= lo (+ a b)) (<= (+ a b) hi)))
(assert (and (<= lo (+ (+ a b) c)) (<= (+ (+ a b) c) hi)))
(assert (and (<= lo (+ b c)) (<= (+ b c) hi)))
(assert (and (<= lo (+ a (+ b c))) (<= (+ a (+ b c)) hi)))
(assert (not (= (+ (+ a b) c) (+ a (+ b c)))))
(check-sat)
(pop)
; Claim 6: overflow edges: hi + positive and lo + negative leave i64 range,
; so the checked addition fails WER-09 instead of wrapping.
(push)
(assert (not (and
  (=> (> b 0) (> (+ hi b) hi))
  (=> (< b 0) (< (+ lo b) lo)))))
(check-sat)
(pop)
; Claim 7: the two concrete boundary steps hi + 1 and lo - 1 leave i64 range.
(push)
(assert (not (and (> (+ hi 1) hi) (< (- lo 1) lo))))
(check-sat)
(pop)
