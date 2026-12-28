; INV-id: WER-28
; Audit anchor soundness (weregild/anchor.blood): unbounded-integer model.
;
; Model:
;   log    = (root, size, log_valid)        ; root is the Merkle head, size the entry count
;   anchor = (a_head, a_size, a_mac)        ; head/size/mac copied out of the log
;   mac    = M(key, root, size)             ; domain-separated keyed SHA-256 digest
;
; M is modeled as a datatype constructor `mac` whose three Int fields are the
; key, root and size. SMT-LIB datatype constructors are injective and
; disjoint, so (mac k r s) = (mac k' r' s') iff k = k', r = r', s = s'.
; This is the "distinct-for-different-args" encoding: changing the key, root
; or size always changes the mac, and no two different key/root/size triples
; collide. Collision resistance of the real SHA-256 primitive remains the
; dependency assumption H-02 (PROOF_HOLES.md); this file proves the anchor
; verification rule given that assumption.
;
; Verify(anchor, log, key) is encoded exactly as anchor_compute + matches:
;   key non-empty (valid) AND log.verify() AND
;   a_head = root AND a_size = size AND a_mac = M(key, root, size).
;
; Every check asserts the negation of one claim; expected: unsat.
(set-logic ALL)
(set-option :random-seed 0)

(declare-datatypes ((Mac 0)) (((mac (mkey Int) (mroot Int) (msize Int)))))

(define-fun verify ((a_head Int) (a_size Int) (a_mac Mac) (k_valid Bool) (log_valid Bool) (root Int) (size Int) (key Int)) Bool
  (and k_valid log_valid (= a_head root) (= a_size size) (= a_mac (mac key root size))))

(declare-const key Int)
(declare-const key2 Int)
(declare-const root Int)
(declare-const size Int)
(declare-const root2 Int)
(declare-const size2 Int)
(declare-const mac2 Mac)
(assert (>= size 0))
(assert (>= size2 0))

; check 1 (a): same log + same key => an anchor built from it verifies (reflexivity)
(push)
(assert (not (verify root size (mac key root size) true true root size key)))
(check-sat)
(pop)

; check 2 (b): a different key => verify false (different key, same head/size)
(push)
(assert (not (= key2 key)))
(assert (verify root size (mac key root size) true true root size key2))
(check-sat)
(pop)

; check 3 (c): rolled-back log (smaller size) => verify false
(push)
(assert (< size2 size))
(assert (verify root size (mac key root size) true true root2 size2 key))
(check-sat)
(pop)

; check 4 (d1): extended log (larger size) => verify false while the anchor size is stale
(push)
(assert (> size2 size))
(assert (verify root size (mac key root size) true true root2 size2 key))
(check-sat)
(pop)

; check 5 (d2): extended log with updated head and size but the old mac => verify false
(push)
(assert (> size2 size))
(assert (verify root2 size2 (mac key root size) true true root2 size2 key))
(check-sat)
(pop)

; check 6 (e): rewritten log with same size but different root => verify false
(push)
(assert (= size2 size))
(assert (not (= root2 root)))
(assert (verify root size (mac key root size) true true root2 size2 key))
(check-sat)
(pop)

; check 7 (f1): anchor mac changed to a different value (without the matching recomputation) => verify false
(push)
(assert (not (= mac2 (mac key root size))))
(assert (verify root size mac2 true true root size key))
(check-sat)
(pop)

; check 8 (f2): the only accepted changed mac is the recomputed one
(push)
(assert (= mac2 (mac key root size)))
(assert (not (verify root size mac2 true true root size key)))
(check-sat)
(pop)

; check 9: empty key => verify false (anchor_compute returns None)
(push)
(assert (verify root size (mac key root size) false true root size key))
(check-sat)
(pop)

; check 10: invalid log (log.verify() false) => verify false (anchor_compute returns None)
(push)
(assert (verify root size (mac key root size) true false root size key))
(check-sat)
(pop)
