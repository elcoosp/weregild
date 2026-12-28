; INV-id: WER-19 (composes WER-01 invoice totals with the WER-02 journal replay model)
; Unbounded integers (QF_NIA). A billing run builds a Draft invoice from symbolic line
; amounts (net_i, tax_i, gross_i = net_i + tax_i), issues it into the InvoiceBook journal
; under a key, and returns the invoice's totals. effective_bps normalization only changes
; each line's tax_i (zero for reverse charge/export/exempt), which stays symbolic here,
; so conservation is independent of the VAT treatment.
;
; Claims:
;   A. n = 1..3 lines: run() totals == invoice totals (subtotal, tax, total) and
;      total == subtotal + tax (WER-01 conservation).
;   B. Journal replay (2 keys, slots 0..1, symbolic initial history of length 0..2):
;      applying a key already recorded returns Replayed with the recorded totals and
;      leaves the journal unchanged; a fresh key is recorded once and a second apply of
;      the same key replays its totals; two distinct keys keep distinct slots and each
;      replays its own totals; replay ignores the new request's amounts; recorded
;      conserving totals replay conserving.
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_NIA)
(set-option :random-seed 0)

; --- A. Conservation: run totals == invoice totals, for n = 1..3 lines ---
(push)
(declare-const net1 Int)
(declare-const tax1 Int)
(declare-const gross1 Int)
(assert (= gross1 (+ net1 tax1)))
(declare-const subtotal1 Int)
(declare-const taxS1 Int)
(declare-const total1 Int)
(assert (= subtotal1 net1))
(assert (= taxS1 tax1))
(assert (= total1 gross1))
(define-fun run_subtotal1 () Int net1)
(define-fun run_tax1 () Int tax1)
(define-fun run_total1 () Int gross1)
(assert (not (and (= run_subtotal1 subtotal1)
                  (= run_tax1 taxS1)
                  (= run_total1 total1)
                  (= total1 (+ subtotal1 taxS1)))))
(check-sat)
(pop)

(push)
(declare-const net1 Int)
(declare-const tax1 Int)
(declare-const gross1 Int)
(declare-const net2 Int)
(declare-const tax2 Int)
(declare-const gross2 Int)
(assert (= gross1 (+ net1 tax1)))
(assert (= gross2 (+ net2 tax2)))
(declare-const subtotal Int)
(declare-const taxS Int)
(declare-const total Int)
(assert (= subtotal (+ net1 net2)))
(assert (= taxS (+ tax1 tax2)))
(assert (= total (+ gross1 gross2)))
(define-fun run_subtotal2 () Int (+ net1 net2))
(define-fun run_tax2 () Int (+ tax1 tax2))
(define-fun run_total2 () Int (+ gross1 gross2))
(assert (not (and (= run_subtotal2 subtotal)
                  (= run_tax2 taxS)
                  (= run_total2 total)
                  (= total (+ subtotal taxS)))))
(check-sat)
(pop)

(push)
(declare-const net1 Int)
(declare-const tax1 Int)
(declare-const gross1 Int)
(declare-const net2 Int)
(declare-const tax2 Int)
(declare-const gross2 Int)
(declare-const net3 Int)
(declare-const tax3 Int)
(declare-const gross3 Int)
(assert (= gross1 (+ net1 tax1)))
(assert (= gross2 (+ net2 tax2)))
(assert (= gross3 (+ net3 tax3)))
(declare-const subtotal Int)
(declare-const taxS Int)
(declare-const total Int)
(assert (= subtotal (+ net1 net2 net3)))
(assert (= taxS (+ tax1 tax2 tax3)))
(assert (= total (+ gross1 gross2 gross3)))
(define-fun run_subtotal3 () Int (+ net1 net2 net3))
(define-fun run_tax3 () Int (+ tax1 tax2 tax3))
(define-fun run_total3 () Int (+ gross1 gross2 gross3))
(assert (not (and (= run_subtotal3 subtotal)
                  (= run_tax3 taxS)
                  (= run_total3 total)
                  (= total (+ subtotal taxS)))))
(check-sat)
(pop)

; --- B. Journal replay with 2 keys (slots 0..1), symbolic initial history ---
(declare-const jlen0 Int)
(assert (and (>= jlen0 0) (<= jlen0 2)))
(declare-const k0 Int)
(declare-const k1j Int)
(declare-const a0s Int)
(declare-const a0t Int)
(declare-const a0x Int)
(declare-const a1s Int)
(declare-const a1t Int)
(declare-const a1x Int)
; journal invariant: recorded keys distinct; recorded invoices conserve
(assert (=> (>= jlen0 2) (not (= k0 k1j))))
(assert (= a0x (+ a0s a0t)))
(assert (= a1x (+ a1s a1t)))

(declare-const key Int)
(declare-const cs Int)
(declare-const ct Int)
(declare-const cx Int)
(assert (= cx (+ cs ct)))

; --- first apply(key, candidate totals (cs,ct,cx)) ---
(define-fun foundA () Bool
  (or (and (>= jlen0 1) (= key k0)) (and (>= jlen0 2) (= key k1j))))
(define-fun recAs () Int (ite (and (>= jlen0 1) (= key k0)) a0s a1s))
(define-fun recAt () Int (ite (and (>= jlen0 1) (= key k0)) a0t a1t))
(define-fun recAx () Int (ite (and (>= jlen0 1) (= key k0)) a0x a1x))
(define-fun appliedA () Bool (and (not foundA) (< jlen0 2)))
(define-fun outAs () Int (ite foundA recAs cs))
(define-fun outAt () Int (ite foundA recAt ct))
(define-fun outAx () Int (ite foundA recAx cx))
(define-fun jlenA () Int (ite appliedA (+ jlen0 1) jlen0))
(define-fun k0A () Int (ite (and appliedA (= jlen0 0)) key k0))
(define-fun k1A () Int (ite (and appliedA (= jlen0 1)) key k1j))
(define-fun a0sA () Int (ite (and appliedA (= jlen0 0)) cs a0s))
(define-fun a0tA () Int (ite (and appliedA (= jlen0 0)) ct a0t))
(define-fun a0xA () Int (ite (and appliedA (= jlen0 0)) cx a0x))
(define-fun a1sA () Int (ite (and appliedA (= jlen0 1)) cs a1s))
(define-fun a1tA () Int (ite (and appliedA (= jlen0 1)) ct a1t))
(define-fun a1xA () Int (ite (and appliedA (= jlen0 1)) cx a1x))

; --- second apply of the same key against state A ---
(define-fun foundB () Bool
  (or (and (>= jlenA 1) (= key k0A)) (and (>= jlenA 2) (= key k1A))))
(define-fun recBs () Int (ite (and (>= jlenA 1) (= key k0A)) a0sA a1sA))
(define-fun recBt () Int (ite (and (>= jlenA 1) (= key k0A)) a0tA a1tA))
(define-fun recBx () Int (ite (and (>= jlenA 1) (= key k0A)) a0xA a1xA))
(define-fun appliedB () Bool (and (not foundB) (< jlenA 2)))
(define-fun outBs () Int (ite foundB recBs cs))
(define-fun outBt () Int (ite foundB recBt ct))
(define-fun outBx () Int (ite foundB recBx cx))
(define-fun jlenB () Int (ite appliedB (+ jlenA 1) jlenA))

; --- distinct second key2 applied against state A ---
(declare-const key2 Int)
(declare-const c2s Int)
(declare-const c2t Int)
(declare-const c2x Int)
(assert (= c2x (+ c2s c2t)))
(define-fun foundC () Bool
  (or (and (>= jlenA 1) (= key2 k0A)) (and (>= jlenA 2) (= key2 k1A))))
(define-fun appliedC () Bool (and (not foundC) (< jlenA 2)))
(define-fun jlenC () Int (ite appliedC (+ jlenA 1) jlenA))
(define-fun k0C () Int (ite (and appliedC (= jlenA 0)) key2 k0A))
(define-fun k1C () Int (ite (and appliedC (= jlenA 1)) key2 k1A))
(define-fun a0sC () Int (ite (and appliedC (= jlenA 0)) c2s a0sA))
(define-fun a0tC () Int (ite (and appliedC (= jlenA 0)) c2t a0tA))
(define-fun a0xC () Int (ite (and appliedC (= jlenA 0)) c2x a0xA))
(define-fun a1sC () Int (ite (and appliedC (= jlenA 1)) c2s a1sA))
(define-fun a1tC () Int (ite (and appliedC (= jlenA 1)) c2t a1tA))
(define-fun a1xC () Int (ite (and appliedC (= jlenA 1)) c2x a1xA))

; --- replay lookup of the original key against state C, with candidate (c3s,c3t,c3x) ---
(declare-const c3s Int)
(declare-const c3t Int)
(declare-const c3x Int)
(assert (= c3x (+ c3s c3t)))
(define-fun foundD () Bool
  (or (and (>= jlenC 1) (= key k0C)) (and (>= jlenC 2) (= key k1C))))
(define-fun recDs () Int (ite (and (>= jlenC 1) (= key k0C)) a0sC a1sC))
(define-fun recDt () Int (ite (and (>= jlenC 1) (= key k0C)) a0tC a1tC))
(define-fun recDx () Int (ite (and (>= jlenC 1) (= key k0C)) a0xC a1xC))
(define-fun outDs () Int (ite foundD recDs c3s))
(define-fun outDt () Int (ite foundD recDt c3t))
(define-fun outDx () Int (ite foundD recDx c3x))

; Claim 4: a key already recorded returns its recorded totals and leaves the journal
; (length, keys, payloads) unchanged; nothing is applied.
(push)
(assert (and foundA
             (not (and (= outAs recAs) (= outAt recAt) (= outAx recAx)
                       (= jlenA jlen0)
                       (= k0A k0) (= k1A k1j)
                       (= a0sA a0s) (= a0tA a0t) (= a0xA a0x)
                       (= a1sA a1s) (= a1tA a1t) (= a1xA a1x)
                       (not appliedA)))))
(check-sat)
(pop)

; Claim 5: a replayed invoice conserves its totals.
(push)
(assert (and foundA (not (= outAx (+ outAs outAt)))))
(check-sat)
(pop)

; Claim 6: a fresh key is recorded once with the candidate invoice totals.
(push)
(assert (and appliedA
             (not (and (= outAs cs) (= outAt ct) (= outAx cx)
                       (= jlenA (+ jlen0 1))
                       (= k0A (ite (= jlen0 0) key k0))
                       (= k1A (ite (= jlen0 1) key k1j))
                       (= a0sA (ite (= jlen0 0) cs a0s))
                       (= a1sA (ite (= jlen0 1) cs a1s))))))
(check-sat)
(pop)

; Claim 7: applying the same key twice replays the first outcome with identical totals
; and leaves the journal length unchanged.
(push)
(assert (and (or foundA appliedA)
             (not (and foundB
                       (= outBs outAs) (= outBt outAt) (= outBx outAx)
                       (= jlenB jlenA)
                       (not appliedB)))))
(check-sat)
(pop)

; Claim 8: appending a fresh key preserves journal key distinctness.
(push)
(assert (and appliedA (>= jlenA 2) (= k0A k1A)))
(check-sat)
(pop)

; Claim 9: two distinct keys are both recorded, and replay after both returns the
; original key's totals; the second key's slot holds its own totals.
(push)
(assert (and (or foundA appliedA)
             appliedC
             (not (= key2 key))
             (not (and foundD
                       (= outDs outAs) (= outDt outAt) (= outDx outAx)
                       (= (ite (= key2 k0C) a0sC a1sC) c2s)
                       (= (ite (= key2 k0C) a0tC a1tC) c2t)
                       (= (ite (= key2 k0C) a0xC a1xC) c2x)))))
(check-sat)
(pop)

; Claim 10: a replay ignores the new request's candidate amounts when they differ.
(push)
(assert (and (or foundA appliedA)
             (= foundD true)
             (not (= c3s recDs))
             (not (= outDs recDs))))
(check-sat)
(pop)
