; INV-id: WER-16 (PDF xref structural core)
; Unbounded integers (QF_LIA). Model of the byte-offset accumulation in
; weregild.pdf/write.blood::build_pages:
;   a document has a header/start offset st >= 0 and k object blocks with byte
;   lengths l_1..l_k >= 1; object i starts at o_i = st + sum_{j<i} l_j.
;   The xref table starts at xref_offset = o_k + l_k = st + sum_{j<=k} l_j
;   (its own length lx >= 1), and startxref holds xref_offset.
; The xref table has k+1 entries: free entry 0, then entry i = o_i for object i.
; A reader that follows startxref seeks to the xref table, then visits entries
; 1..k in table order and reads the object at each offset. Because o_1 < ... < o_k
; (strictly increasing prefix sums) and every o_i lies in [st, xref_offset), the
; reader reads exactly k distinct objects in document order.
; Proven for k = 1..5, symbolic lengths and start offset:
;   A. offsets are strictly increasing (and so distinct);
;   B. prefix-sum identity: o_k and xref_offset equal start + summed lengths;
;   C. xref entries equal o_i, lie before startxref, and are strictly ordered,
;      so following startxref yields the k objects in order.
; Caveat: byte-level header/trailer validation and pkg/pdf parsing remain the T2/T4
; oracle (proof/wer16_pdf.json); this is the structural xref lemma only, and it
; assumes offsets fit in the emitted u64 range (no wraparound).
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_LIA)
(set-option :random-seed 0)

; ================= k = 1 =================
(push)
(declare-const st Int)
(declare-const l1 Int)
(declare-const lx Int)
(assert (and (>= st 0) (>= l1 1) (>= lx 1)))
(declare-const o1 Int)
(declare-const xo Int)
(assert (= o1 st))
(assert (= xo (+ o1 l1)))
(declare-const sx Int)
(assert (= sx xo))
; A: object 1 starts before the xref table.
(push)
(assert (not (< o1 xo)))
(check-sat)
(pop)
; B: prefix sums.
(push)
(assert (not (and (= o1 st) (= xo (+ st l1)))))
(check-sat)
(pop)
; C: reader entry 1 = o1, inside [st, xo), and startxref = xo.
(push)
(declare-const e1 Int)
(assert (and (= e1 o1) (= sx xo)))
(assert (not (and (<= st e1) (< e1 sx) (< e1 xo))))
(check-sat)
(pop)
(pop)

; ================= k = 2 =================
(push)
(declare-const st Int)
(declare-const l1 Int)
(declare-const l2 Int)
(declare-const lx Int)
(assert (and (>= st 0) (>= l1 1) (>= l2 1) (>= lx 1)))
(declare-const o1 Int)
(declare-const o2 Int)
(declare-const xo Int)
(assert (= o1 st))
(assert (= o2 (+ o1 l1)))
(assert (= xo (+ o2 l2)))
(declare-const sx Int)
(assert (= sx xo))
; A: strictly increasing offsets.
(push)
(assert (not (and (< o1 o2) (< o2 xo) (not (= o1 o2)))))
(check-sat)
(pop)
; B: prefix sums.
(push)
(assert (not (and (= o2 (+ st l1)) (= xo (+ st l1 l2)))))
(check-sat)
(pop)
; C: reader entries in order.
(push)
(declare-const e1 Int)
(declare-const e2 Int)
(assert (and (= e1 o1) (= e2 o2) (= sx xo)))
(assert (not (and (<= st e1) (< e1 e2) (< e2 sx)
                  (not (= e1 e2)))))
(check-sat)
(pop)
(pop)

; ================= k = 3 =================
(push)
(declare-const st Int)
(declare-const l1 Int)
(declare-const l2 Int)
(declare-const l3 Int)
(declare-const lx Int)
(assert (and (>= st 0) (>= l1 1) (>= l2 1) (>= l3 1) (>= lx 1)))
(declare-const o1 Int)
(declare-const o2 Int)
(declare-const o3 Int)
(declare-const xo Int)
(assert (= o1 st))
(assert (= o2 (+ o1 l1)))
(assert (= o3 (+ o2 l2)))
(assert (= xo (+ o3 l3)))
(declare-const sx Int)
(assert (= sx xo))
; A: strictly increasing offsets.
(push)
(assert (not (and (< o1 o2) (< o2 o3) (< o3 xo)
                  (not (= o1 o3)))))
(check-sat)
(pop)
; B: prefix sums.
(push)
(assert (not (and (= o3 (+ st l1 l2)) (= xo (+ st l1 l2 l3)))))
(check-sat)
(pop)
; C: reader entries in order.
(push)
(declare-const e1 Int)
(declare-const e2 Int)
(declare-const e3 Int)
(assert (and (= e1 o1) (= e2 o2) (= e3 o3) (= sx xo)))
(assert (not (and (<= st e1) (< e1 e2) (< e2 e3) (< e3 sx)
                  (not (= e1 e3)))))
(check-sat)
(pop)
(pop)

; ================= k = 4 =================
(push)
(declare-const st Int)
(declare-const l1 Int)
(declare-const l2 Int)
(declare-const l3 Int)
(declare-const l4 Int)
(declare-const lx Int)
(assert (and (>= st 0) (>= l1 1) (>= l2 1) (>= l3 1) (>= l4 1) (>= lx 1)))
(declare-const o1 Int)
(declare-const o2 Int)
(declare-const o3 Int)
(declare-const o4 Int)
(declare-const xo Int)
(assert (= o1 st))
(assert (= o2 (+ o1 l1)))
(assert (= o3 (+ o2 l2)))
(assert (= o4 (+ o3 l3)))
(assert (= xo (+ o4 l4)))
(declare-const sx Int)
(assert (= sx xo))
; A: strictly increasing offsets.
(push)
(assert (not (and (< o1 o2) (< o2 o3) (< o3 o4) (< o4 xo)
                  (not (= o1 o4)))))
(check-sat)
(pop)
; B: prefix sums.
(push)
(assert (not (and (= o4 (+ st l1 l2 l3)) (= xo (+ st l1 l2 l3 l4)))))
(check-sat)
(pop)
; C: reader entries in order.
(push)
(declare-const e1 Int)
(declare-const e2 Int)
(declare-const e3 Int)
(declare-const e4 Int)
(assert (and (= e1 o1) (= e2 o2) (= e3 o3) (= e4 o4) (= sx xo)))
(assert (not (and (<= st e1) (< e1 e2) (< e2 e3) (< e3 e4) (< e4 sx)
                  (not (= e1 e4)))))
(check-sat)
(pop)
(pop)

; ================= k = 5 =================
(push)
(declare-const st Int)
(declare-const l1 Int)
(declare-const l2 Int)
(declare-const l3 Int)
(declare-const l4 Int)
(declare-const l5 Int)
(declare-const lx Int)
(assert (and (>= st 0) (>= l1 1) (>= l2 1) (>= l3 1) (>= l4 1) (>= l5 1) (>= lx 1)))
(declare-const o1 Int)
(declare-const o2 Int)
(declare-const o3 Int)
(declare-const o4 Int)
(declare-const o5 Int)
(declare-const xo Int)
(assert (= o1 st))
(assert (= o2 (+ o1 l1)))
(assert (= o3 (+ o2 l2)))
(assert (= o4 (+ o3 l3)))
(assert (= o5 (+ o4 l4)))
(assert (= xo (+ o5 l5)))
(declare-const sx Int)
(assert (= sx xo))
; A: strictly increasing offsets.
(push)
(assert (not (and (< o1 o2) (< o2 o3) (< o3 o4) (< o4 o5) (< o5 xo)
                  (not (= o1 o5)))))
(check-sat)
(pop)
; B: prefix sums.
(push)
(assert (not (and (= o5 (+ st l1 l2 l3 l4)) (= xo (+ st l1 l2 l3 l4 l5)))))
(check-sat)
(pop)
; C: reader entries in order.
(push)
(declare-const e1 Int)
(declare-const e2 Int)
(declare-const e3 Int)
(declare-const e4 Int)
(declare-const e5 Int)
(assert (and (= e1 o1) (= e2 o2) (= e3 o3) (= e4 o4) (= e5 o5) (= sx xo)))
(assert (not (and (<= st e1) (< e1 e2) (< e2 e3) (< e3 e4) (< e4 e5) (< e5 sx)
                  (not (= e1 e5)))))
(check-sat)
(pop)
(pop)
