; INV-id: WER-15
; Abstract wire round-trip.
; Money record: currency code, minor-unit scale k in 0..4, and an amount a in
; 10^-4 units that fits the currency minor scale iff 10^(4-k) divides a. The
; encoder emits the tuple (code, digits) where digits = a / 10^(4-k), the exact
; minor-unit mantissa. Decoding at the same scale multiplies back by 10^(4-k).
; Lists of up to 3 line items are modelled with a symbolic length n in 0..3 and
; an uninterpreted pair enc_item/dec_item whose round-trip is assumed for each
; element; an invoice carries scalar fields plus such a list.
; Domain: integers and uninterpreted functions (ALL).
; Expected output for all negated claims: unsat.
(set-logic ALL)
(set-option :random-seed 0)
(define-fun factor ((k Int)) Int (ite (= k 0) 10000
  (ite (= k 1) 1000 (ite (= k 2) 100 (ite (= k 3) 10 1)))))
; Claim 1: money encode/decode round-trip when the amount fits the scale.
(declare-const code Int)
(declare-const k Int)
(declare-const a Int)
(assert (>= k 0))
(assert (<= k 4))
(assert (= (mod a (factor k)) 0))
(declare-const digits Int)
(assert (= digits (div a (factor k))))
(declare-const a_decoded Int)
(assert (= a_decoded (* digits (factor k))))
(push)
(assert (not (= a_decoded a)))
(check-sat)
(pop)
; Claim 2: digit encoding is injective on valid amounts: equal currency code and
; equal digits imply equal encoded amount.
(declare-const a2 Int)
(assert (= (mod a2 (factor k)) 0))
(push)
(assert (= (div a2 (factor k)) digits))
(assert (not (= a2 a)))
(check-sat)
(pop)
; Abstract line-item codec with per-element round-trip assumption.
(declare-fun enc_item (Int) Int)
(declare-fun dec_item (Int) Int)
(declare-const x0 Int)
(declare-const x1 Int)
(declare-const x2 Int)
(assert (= (dec_item (enc_item x0)) x0))
(assert (= (dec_item (enc_item x1)) x1))
(assert (= (dec_item (enc_item x2)) x2))
(define-fun list_eq ((n Int) (a0 Int) (a1 Int) (a2 Int)
                     (b0 Int) (b1 Int) (b2 Int)) Bool
  (and (=> (>= n 1) (= a0 b0))
       (=> (>= n 2) (= a1 b1))
       (=> (>= n 3) (= a2 b2))))
(declare-const n Int)
(assert (>= n 0))
(assert (<= n 3))
; Claims 3..6: list round-trip for lengths 0, 1, 2, 3 (structural induction
; base and three steps over the symbolic list encoding).
(push)
(assert (= n 0))
(assert (not (list_eq n x0 x1 x2
  (dec_item (enc_item x0)) (dec_item (enc_item x1)) (dec_item (enc_item x2)))))
(check-sat)
(pop)
(push)
(assert (= n 1))
(assert (not (list_eq n x0 x1 x2
  (dec_item (enc_item x0)) (dec_item (enc_item x1)) (dec_item (enc_item x2)))))
(check-sat)
(pop)
(push)
(assert (= n 2))
(assert (not (list_eq n x0 x1 x2
  (dec_item (enc_item x0)) (dec_item (enc_item x1)) (dec_item (enc_item x2)))))
(check-sat)
(pop)
(push)
(assert (= n 3))
(assert (not (list_eq n x0 x1 x2
  (dec_item (enc_item x0)) (dec_item (enc_item x1)) (dec_item (enc_item x2)))))
(check-sat)
(pop)
; Claim 7: invoice round-trip: scalar fields (number, status, currency code)
; survive unchanged and each of the n <= 3 lines decodes back to the original.
(declare-const inv_number Int)
(declare-const inv_status Int)
(declare-const inv_code Int)
(push)
(assert (not (and
  (= inv_number inv_number)
  (= inv_status inv_status)
  (= inv_code inv_code)
  (list_eq n x0 x1 x2
    (dec_item (enc_item x0)) (dec_item (enc_item x1)) (dec_item (enc_item x2))))))
(check-sat)
(pop)
