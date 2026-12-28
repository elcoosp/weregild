; INV-id: WER-24
; Cycle geometry over unbounded integers (QF_NIA): half-open day ranges [start, end).
; Model: days(a) = a.end - a.start on valid cycles (end >= start); overlap(a,b) =
; max(0, min(a.end,b.end) - max(a.start,b.start)); contains(c,d) = c.start <= d < c.end.
; Saturation (i64.saturating_sub) only matters on extreme direct literals outside the
; valid-cycle domain; claim 9 shows it is still non-negative, and claim 10 shows the
; Cycle.new guard (start >= 0 or end <= start + i64.MAX) keeps end - start inside i64
; so the exact subtraction model equals the saturating implementation.
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_NIA)
(set-option :random-seed 0)

(define-fun cmin ((x Int) (y Int)) Int (ite (< x y) x y))
(define-fun cmax ((x Int) (y Int)) Int (ite (> x y) x y))
(define-fun days ((s Int) (e Int)) Int (- e s))
(define-fun ov ((a0 Int) (a1 Int) (b0 Int) (b1 Int)) Int
  (ite (> (cmin a1 b1) (cmax a0 b0)) (- (cmin a1 b1) (cmax a0 b0)) 0))
(define-fun contains ((c0 Int) (c1 Int) (d Int)) Bool (and (<= c0 d) (< d c1)))

(declare-const a0 Int)
(declare-const a1 Int)
(declare-const b0 Int)
(declare-const b1 Int)
(declare-const d Int)
; valid cycles: end >= start
(assert (and (>= a1 a0) (>= b1 b0)))

; Claim 1: a valid cycle has non-negative days.
(push)
(assert (not (>= (days a0 a1) 0)))
(check-sat)
(pop)

; Claim 2: a valid non-empty cycle (end > start) has days >= 1.
(push)
(assert (and (> a1 a0) (not (>= (days a0 a1) 1))))
(check-sat)
(pop)

; Claim 3: overlap is non-negative.
(push)
(assert (not (>= (ov a0 a1 b0 b1) 0)))
(check-sat)
(pop)

; Claim 4: overlap is bounded by min(days(a), days(b)).
(push)
(assert (or (> (ov a0 a1 b0 b1) (days a0 a1))
            (> (ov a0 a1 b0 b1) (days b0 b1))))
(check-sat)
(pop)

; Claim 5: overlap is symmetric.
(push)
(assert (not (= (ov a0 a1 b0 b1) (ov b0 b1 a0 a1))))
(check-sat)
(pop)

; Claim 6: a day contained in both cycles forces overlap >= 1.
(push)
(assert (and (contains a0 a1 d) (contains b0 b1 d)
             (not (>= (ov a0 a1 b0 b1) 1))))
(check-sat)
(pop)

; Claim 7: a contained day gives positive overlap with its unit day [d, d+1).
(push)
(assert (and (contains a0 a1 d)
             (not (>= (ov a0 a1 d (+ d 1)) 1))))
(check-sat)
(pop)

; Claim 8: disjoint valid cycles have zero overlap.
(push)
(assert (and (or (<= a1 b0) (<= b1 a0))
             (not (= (ov a0 a1 b0 b1) 0))))
(check-sat)
(pop)

; Saturating i64 subtraction (model of std.i64.saturating_sub).
(define-fun i64max () Int 9223372036854775807)
(define-fun i64min () Int (- 0 9223372036854775808))
(define-fun sat_sub ((x Int) (y Int)) Int
  (let ((z (- x y)))
    (ite (> z i64max) i64max (ite (< z i64min) i64min z))))

(declare-const s Int)
(declare-const e Int)

; Claim 9: saturating subtraction of a valid direct-literal range is never negative.
(push)
(assert (and (>= s i64min) (<= s i64max)
             (>= e i64min) (<= e i64max)
             (>= e s)
             (not (>= (sat_sub e s) 0))))
(check-sat)
(pop)

; Claim 10: a Cycle.new-accepted valid range never overflows i64, so the
; saturating subtraction equals the exact difference e - s.
(push)
(assert (and (>= s i64min) (<= s i64max)
             (>= e i64min) (<= e i64max)
             (>= e s)
             (or (>= s 0) (<= e (+ s i64max)))
             (not (= (sat_sub e s) (- e s)))))
(check-sat)
(pop)
