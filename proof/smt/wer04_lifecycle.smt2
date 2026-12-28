; INV-id: WER-04
; Invoice lifecycle transition relation, encoded from weregild/invoice.blood.
; States: 0=Draft, 1=Issued, 2=Paid, 3=Void.
; Commands: 0=AddLine, 1=Issue, 2=Pay, 3=Void.
; Result codes: 0..3 = next state on success;
;   4 = InvoiceError.InvalidTransition
;   5 = InvoiceError.NotIssued
;   6 = InvoiceError.AlreadyPaid
;   7 = InvoiceError.EmptyInvoice
;   8 = InvoiceError.MissingNumber
; Guards has_lines / has_number are abstract booleans.
; Exact source rows:
;   AddLine: Draft -> Draft; Issued/Paid/Void -> InvalidTransition.
;   Issue: Draft -> EmptyInvoice if !has_lines (checked first),
;          else MissingNumber if !has_number, else Issued;
;          Issued/Paid/Void -> InvalidTransition.
;   Pay: Draft -> NotIssued; Issued -> Paid; Paid -> AlreadyPaid;
;        Void -> InvalidTransition.
;   Void: Draft/Issued -> Void; Paid/Void -> InvalidTransition.
; Every (check-sat) asserts the negation of one claim; expected output: unsat.
(set-logic QF_NIA)
(set-option :random-seed 0)

(define-fun next ((st Int) (cmd Int) (hl Bool) (hn Bool)) Int
  (ite (= cmd 0)
       (ite (= st 0) 0 4)
       (ite (= cmd 1)
            (ite (= st 0)
                 (ite (not hl) 7 (ite (not hn) 8 1))
                 4)
            (ite (= cmd 2)
                 (ite (= st 0) 5
                      (ite (= st 1) 2
                           (ite (= st 2) 6 4)))
                 (ite (= st 0) 3
                      (ite (= st 1) 3 4))))))

; Rank: Draft=0, Issued=1, Paid=2, Void=3.
(define-fun rank ((st Int)) Int
  (ite (= st 0) 0 (ite (= st 1) 1 (ite (= st 2) 2 3))))

; Claim 1 (a): Paid is absorbing and returns exactly the source error per command.
(push)
(declare-const cmd Int)
(declare-const hl Bool)
(declare-const hn Bool)
(assert (and (>= cmd 0) (<= cmd 3)))
(declare-const r Int)
(assert (= r (next 2 cmd hl hn)))
(assert (or
  (and (= cmd 0) (not (= r 4)))
  (and (= cmd 1) (not (= r 4)))
  (and (= cmd 2) (not (= r 6)))
  (and (= cmd 3) (not (= r 4)))))
(check-sat)
(pop)

; Claim 2 (a): Void is absorbing: every command fails with InvalidTransition.
(push)
(declare-const cmd Int)
(declare-const hl Bool)
(declare-const hn Bool)
(assert (and (>= cmd 0) (<= cmd 3)))
(assert (not (= (next 3 cmd hl hn) 4)))
(check-sat)
(pop)

; Claim 3 (b): no one-step successful transition from a non-Draft state returns
; to Draft. This is a universal invariant over all states/commands/guards.
(push)
(declare-const st Int)
(declare-const cmd Int)
(declare-const hl Bool)
(declare-const hn Bool)
(assert (and (>= st 1) (<= st 3)))
(assert (and (>= cmd 0) (<= cmd 3)))
(assert (= (next st cmd hl hn) 0))
(check-sat)
(pop)

; Claim 4 (b): ranking-function monotonicity (unbounded induction).
; Every successful transition is non-decreasing in rank, and once away from
; Draft it strictly increases rank. Since rank is bounded by 3, any path that
; leaves Draft can take at most 2 more successful transitions and can never
; return to Draft; in particular no path of length <= 8 returns to Draft.
(push)
(declare-const st Int)
(declare-const cmd Int)
(declare-const hl Bool)
(declare-const hn Bool)
(assert (and (>= st 0) (<= st 3)))
(assert (and (>= cmd 0) (<= cmd 3)))
(declare-const r Int)
(assert (= r (next st cmd hl hn)))
(assert (and (<= 0 r) (<= r 3)))
(assert (or
  (< (rank r) (rank st))
  (and (>= st 1) (not (> (rank r) (rank st))))))
(check-sat)
(pop)

; Claim 5 (b): a 2-step witness from any non-Draft state cannot land in Draft
; (composition of two successful transitions).
(push)
(declare-const st Int)
(declare-const c1 Int)
(declare-const c2 Int)
(declare-const h1 Bool)
(declare-const n1 Bool)
(declare-const h2 Bool)
(declare-const n2 Bool)
(assert (and (>= st 1) (<= st 3)))
(assert (and (>= c1 0) (<= c1 3)))
(assert (and (>= c2 0) (<= c2 3)))
(declare-const s1 Int)
(assert (= s1 (next st c1 h1 n1)))
(assert (and (<= 0 s1) (<= s1 3)))
(declare-const s2 Int)
(assert (= s2 (next s1 c2 h2 n2)))
(assert (= s2 0))
(check-sat)
(pop)

; Claim 6 (c): Issue succeeds only if has_lines and has_number.
(push)
(declare-const st Int)
(declare-const hl Bool)
(declare-const hn Bool)
(assert (and (>= st 0) (<= st 3)))
(assert (= (next st 1 hl hn) 1))
(assert (or (not hl) (not hn)))
(check-sat)
(pop)

; Claim 7: exact Draft/Issue guard priority and error codes.
(push)
(declare-const hl Bool)
(declare-const hn Bool)
(assert (or
  (and (not hl) (not (= (next 0 1 hl hn) 7)))
  (and hl (not hn) (not (= (next 0 1 hl hn) 8)))
  (and hl hn (not (= (next 0 1 hl hn) 1)))))
(check-sat)
(pop)

; Claim 8: remaining documented error variants on reachable rows.
(push)
(declare-const st Int)
(assert (and (>= st 0) (<= st 3)))
(assert (or
  (not (= (next 0 2 false false) 5))     ; Draft Pay -> NotIssued
  (not (= (next 1 2 false false) 2))     ; Issued Pay -> Paid
  (not (= (next 1 3 false false) 3))     ; Issued Void -> Void
  (not (= (next 1 0 false false) 4))     ; Issued AddLine -> InvalidTransition
  (not (= (next 1 1 false false) 4))     ; Issued Issue -> InvalidTransition
  (not (= (next 0 0 false false) 0))))   ; Draft AddLine -> Draft
(check-sat)
(pop)
