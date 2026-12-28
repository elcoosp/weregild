; INV-id: WER-13
; Usage ledger idempotency model (QF_AUFLIA).
; Ledger map id -> payload code (0 = absent, payload codes >= 1); count and total are the
; tracked number of accepted events and summed quantity. Ingest outcome:
; 0 Accepted (fresh id), 1 Duplicate (same id and same payload), 2 Conflict (same id,
; different payload). A fresh id stores the event and adds one to count/total; duplicate
; and conflict return without mutating the ledger, count or total.
; All (check-sat) obligations assert the negation of one claim; expected: unsat.
(set-logic QF_AUFLIA)
(set-option :random-seed 0)
(declare-const ledger0 (Array Int Int))
(declare-const eid Int)
(declare-const epay Int)
(declare-const qty Int)
(assert (>= eid 0))
(assert (>= epay 1))
(assert (> qty 0))
(declare-const stored Int)
(assert (= stored (select ledger0 eid)))
(define-fun present () Bool (> stored 0))
(define-fun same () Bool (and present (= stored epay)))
(declare-const outcome Int)
(assert (= outcome (ite present (ite same 1 2) 0)))
(declare-const ledger1 (Array Int Int))
(assert (= ledger1 (ite (= outcome 0) (store ledger0 eid epay) ledger0)))
(declare-const count0 Int)
(declare-const total0 Int)
(assert (>= count0 0))
(assert (>= total0 0))
(declare-const count1 Int)
(declare-const total1 Int)
(assert (= count1 (ite (= outcome 0) (+ count0 1) count0)))
(assert (= total1 (ite (= outcome 0) (+ total0 qty) total0)))
; second ingest of the same event on ledger1
(declare-const stored1 Int)
(assert (= stored1 (select ledger1 eid)))
(define-fun present1 () Bool (> stored1 0))
(define-fun same1 () Bool (and present1 (= stored1 epay)))
(declare-const outcome2 Int)
(assert (= outcome2 (ite present1 (ite same1 1 2) 0)))
(declare-const ledger2 (Array Int Int))
(assert (= ledger2 (ite (= outcome2 0) (store ledger1 eid epay) ledger1)))
(declare-const count2 Int)
(declare-const total2 Int)
(assert (= count2 (ite (= outcome2 0) (+ count1 1) count1)))
(assert (= total2 (ite (= outcome2 0) (+ total1 qty) total1)))

; check 1: an event whose id is already present is never Accepted
(push)
(assert (and present (= outcome 0)))
(check-sat)
(pop)
; check 2: ingesting an already-present id leaves count and total unchanged
(push)
(assert (and present (not (and (= count1 count0) (= total1 total0)))))
(check-sat)
(pop)
; check 3: Duplicate (same id, same payload) changes nothing
(push)
(assert (and present same (not (and (= outcome 1) (= ledger1 ledger0) (= count1 count0) (= total1 total0)))))
(check-sat)
(pop)
; check 4: Conflict (same id, different payload) changes nothing
(push)
(assert (and present (not same) (not (and (= outcome 2) (= ledger1 ledger0) (= count1 count0) (= total1 total0)))))
(check-sat)
(pop)
; check 5: a conflict maps to outcome 2 and leaves the ledger map identical
(push)
(assert (and present (not (= stored epay)) (not (and (= outcome 2) (= ledger1 ledger0)))))
(check-sat)
(pop)
; check 6: a fresh id is Accepted, stored, and raises count by 1 and total by qty > 0
(push)
(assert (and (not present) (not (and (= outcome 0) (= (select ledger1 eid) epay) (= count1 (+ count0 1)) (= total1 (+ total0 qty)) (> total1 total0) (> count1 count0)))))
(check-sat)
(pop)
; check 7: after one ingest the event id is present in the ledger
(push)
(assert (not present1))
(check-sat)
(pop)
; check 8: re-ingesting the same event is never Accepted
(push)
(assert (= outcome2 0))
(check-sat)
(pop)
; check 9: re-ingesting the same event never changes ledger, count or total
(push)
(assert (not (and (not (= outcome2 0)) (= ledger2 ledger1) (= count2 count1) (= total2 total1))))
(check-sat)
(pop)
; check 10: accepted-then-reingested same event is Duplicate (counts once)
(push)
(assert (and (= outcome 0) (not (and (= outcome2 1) (= ledger2 ledger1) (= count2 count1) (= total2 total1)))))
(check-sat)
(pop)
; check 11: conflicted-then-reingested same event stays Conflict
(push)
(assert (and (= outcome 2) (not (= outcome2 2))))
(check-sat)
(pop)
