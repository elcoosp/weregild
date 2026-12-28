; INV-id: WER-02
; InvoiceBook idempotency model (QF_LIA). States: 0 Draft, 1 Issued, 2 Paid, 3 Void.
; Commands: 0 Issue, 1 Pay, 2 Void. Journal slots 0..2 hold (key, recorded invoice state);
; initial journal length is 0..2, so every key history of length 1..2 with keys from {k1,k2}
; and commands from {Issue,Pay,Void} is an instance of this model (keys and commands are
; symbolic, so the proof covers that finite instantiation and more).
; Each check asserts the negation of one claim; every check-sat must answer unsat.
(set-logic QF_LIA)
(set-option :random-seed 0)
(declare-const cur0 Int)
(assert (and (>= cur0 0) (<= cur0 3)))
(declare-const jlen0 Int)
(assert (and (>= jlen0 0) (<= jlen0 2)))
(declare-const k0 Int)
(declare-const k1 Int)
(declare-const k2 Int)
(declare-const v0 Int)
(declare-const v1 Int)
(declare-const v2 Int)
; journal invariant: keys present in the journal are pairwise distinct
(assert (=> (>= jlen0 2) (not (= k0 k1))))
(define-fun valid ((s Int) (c Int)) Bool
  (or (and (= c 0) (= s 0))
      (and (= c 1) (= s 1))
      (and (= c 2) (or (= s 0) (= s 1)))))
(define-fun nxt ((s Int) (c Int)) Int
  (ite (= c 0) 1 (ite (= c 1) 2 3)))
(declare-const key Int)
(declare-const c1 Int)
(declare-const c2 Int)
(assert (and (>= c1 0) (<= c1 2)))
(assert (and (>= c2 0) (<= c2 2)))
; --- first apply(key, c1) ---
(define-fun found1 () Bool
  (or (and (>= jlen0 1) (= key k0)) (and (>= jlen0 2) (= key k1))))
(define-fun rec1 () Int (ite (and (>= jlen0 1) (= key k0)) v0 v1))
(define-fun valid1 () Bool (valid cur0 c1))
(define-fun applied1 () Bool (and (not found1) valid1))
(define-fun failed1 () Bool (and (not found1) (not valid1)))
(define-fun next1 () Int (nxt cur0 c1))
(define-fun outcome1-inv () Int (ite found1 rec1 next1))
(define-fun cur1 () Int (ite applied1 next1 cur0))
(define-fun jlen1 () Int (ite applied1 (+ jlen0 1) jlen0))
(define-fun k0s () Int (ite (and applied1 (= jlen0 0)) key k0))
(define-fun v0s () Int (ite (and applied1 (= jlen0 0)) next1 v0))
(define-fun k1s () Int (ite (and applied1 (= jlen0 1)) key k1))
(define-fun v1s () Int (ite (and applied1 (= jlen0 1)) next1 v1))
(define-fun k2s () Int (ite (and applied1 (= jlen0 2)) key k2))
(define-fun v2s () Int (ite (and applied1 (= jlen0 2)) next1 v2))
; --- second apply(same key, c2) ---
(define-fun found2 () Bool
  (or (and (>= jlen1 1) (= key k0s))
      (and (>= jlen1 2) (= key k1s))
      (and (>= jlen1 3) (= key k2s))))
(define-fun rec2 () Int
  (ite (and (>= jlen1 1) (= key k0s)) v0s
    (ite (and (>= jlen1 2) (= key k1s)) v1s v2s)))
(define-fun valid2 () Bool (valid cur1 c2))
(define-fun applied2 () Bool (and (not found2) valid2))
(define-fun next2 () Int (nxt cur1 c2))
(define-fun cur2 () Int (ite applied2 next2 cur1))
(define-fun jlen2 () Int (ite applied2 (+ jlen1 1) jlen1))
; check 1: if the first apply succeeded or replayed, the key is present for the second apply
(push)
(assert (and (or found1 valid1) (not found2)))
(check-sat)
(pop)
; check 2: the second apply replays the same recorded invoice as the first outcome
(push)
(assert (and (or found1 valid1) (not (= rec2 outcome1-inv))))
(check-sat)
(pop)
; check 3: the second apply leaves journal length and current state unchanged
(push)
(assert (and (or found1 valid1) (not (and (= jlen2 jlen1) (= cur2 cur1)))))
(check-sat)
(pop)
; check 4: a failed command leaves journal length and current state unchanged
(push)
(assert (and failed1 (not (and (= jlen1 jlen0) (= cur1 cur0)))))
(check-sat)
(pop)
; check 5: a failed command does not record the key (key absent after the failure)
(push)
(assert (and failed1 found2))
(check-sat)
(pop)
; check 6: a key present at slot 0 (history length 1) replays its recorded invoice without mutation
(push)
(assert (and (>= jlen0 1) (= key k0) (not (and found1 (= rec1 v0) (= jlen1 jlen0) (= cur1 cur0) (= k0s k0) (= v0s v0)))))
(check-sat)
(pop)
; check 7: a key present at slot 1 (history length 2) replays its recorded invoice without mutation
(push)
(assert (and (>= jlen0 2) (= key k1) (not (and found1 (= rec1 v1) (= jlen1 jlen0) (= cur1 cur0) (= k1s k1) (= v1s v1)))))
(check-sat)
(pop)
; check 8: an Applying step keeps journal keys pairwise distinct
(push)
(assert (and applied1 (or (and (>= jlen1 2) (= k0s k1s)) (and (>= jlen1 3) (or (= k0s k2s) (= k1s k2s))))))
(check-sat)
(pop)
; check 9: explicit Issued-state history: Pay succeeds, then the same key replays Paid
(push)
(assert (and (= cur0 1) (= jlen0 0) (= c1 1) (not (and applied1 (= cur1 2) (= jlen1 1) found2 (= rec2 2) (= jlen2 jlen1)))))
(check-sat)
(pop)
; check 10: explicit Issued-state history: Issue fails and records nothing
(push)
(assert (and (= cur0 1) (= jlen0 0) (= c1 0) (not (and failed1 (= jlen1 0) (= cur1 1) (not found2)))))
(check-sat)
(pop)
