import LaneEndBankRows

namespace Program.LaneEndCharge
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput
open BankTable (descriptor record)
open AccountView (dataPtr keyPtr)
open LaneEndFrame LaneEndAdvance LaneEndTailKeys
variable {p len n pid : Ptr} {xs : List SerializedAccSpec} {i j used : Nat}
    {e : FirmRule.Env} {find : List Bytes → Option Key}

open LaneEndBankRows LaneEndLedgerView
open LaneEndCredit (Ledger pay limit)
open LaneEndLedger (ledger)
open LaneEndLookup (tail)
variable {atoms : Ptr} {cash row : Raw} {paid : Ledger} {v w : SvmState}

abbrev debit (p : Ptr) (xs : List SerializedAccSpec) (n pid atoms : Ptr) :=
  LaneEndStages.payIfDue (accPtr p xs 3) (accPtr p xs 5) n pid atoms

variable (h : Prefix s p len xs)
    (ctx : Context s t p len n (ptr p xs 3) pid xs used (record s p xs 3) e find)
    (positive : 0 < atoms.toNat)

structure Paid (s t v : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (m cash : Raw)
    (amount : Nat) (paid : Ledger) : Prop where
  selected : ∃ j, 5 < j ∧ j < xs.length ∧ record s p xs j = cash ∧
    LaneEndPaid.Effect t v (ptr p xs 3) (ptr p xs j) m cash amount paid
  cashSize : cash.data.length = 76
  level : v.stackSp = t.stackSp
  withinLimit : read m.data 83 8 + amount ≤ limit
  charge : pay (ledger cash) amount = some paid

def Refusal (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (n pid atoms : Ptr) :=
  ∃ code v, debit p xs n pid atoms s = .err code v ∧ traceOf v = traceOf s ∧
    OwnerReceipt.visible s (.err code v) = s

theorem stable (m l n : Ptr) : CollectLogLevel.Stable (LaneEndPay.credit m l n) := by
  unfold LaneEndPay.credit Owner.bump
  repeat' first
    | exact LaneEndLevel.guardLevel _ _
    | (refine CollectLogLevel.bind ?_ ?_)
    | (intro s x t h; cases h; rfl)
    | intro _

include ctx positive

theorem missing (no : request e find (record s p xs 3) (tail s p xs) = none) :
    Refusal t p xs n pid atoms := by
  obtain ⟨c,u,err,trace,back⟩ := (LaneEndCashLookup.refused ctx).mp no
  unfold LaneEndLedgerView.run at err
  refine ⟨c,u,?_,trace,back⟩
  have pos : atoms > 0 := UInt64.lt_iff_toNat_lt.mpr positive
  rw [debit,LaneEndStages.payIfDue,ite_eq_left pos,LaneEndCounter.fail err]

include h

theorem found (yes : request e find (record s p xs 3) (tail s p xs) = some cash) :
    ∃ j u, 5 < j ∧ j < xs.length ∧ record s p xs j = cash ∧ Frame t u 96 ∧
      debit p xs n pid atoms t = LaneEndPay.credit (ptr p xs 3) (ptr p xs j) atoms u ∧
      LaneEndLedger.Layout u (ptr p xs 3) (ptr p xs j) (record s p xs 3) cash := by
  obtain ⟨j,u,lo,hi,rfl,call,fr,addr,im⟩ := LaneEndCashLookup.selected ctx yes
  refine ⟨j,u,lo,hi,rfl,fr,LaneEndStages.payment positive call addr,
    image h (GovernInput.compose ctx.setup fr) (by omega),h.ms,im.image,im.size,.inl ?_⟩
  rw [← h.ms]
  exact apart h (by omega) hi

theorem accepted (yes : request e find (record s p xs 3) (tail s p xs) = some cash)
    (paidOk : pay (ledger cash) atoms.toNat = some paid)
    (cap : read (record s p xs 3).data 83 8 + atoms.toNat ≤ limit) :
    ∃ u v, Frame t u 96 ∧ debit p xs n pid atoms t = .ok () v ∧
      Paid s u v p xs (record s p xs 3) cash atoms.toNat paid := by
  obtain ⟨j,u,lo,hi,eq,fr,op,lay⟩ := found h ctx positive yes
  obtain ⟨v,ok⟩ := (LaneEndPayment.decision lay positive).mpr ⟨⟨paid,paidOk⟩,cap⟩
  have facts := LaneEndPayment.receipt lay positive
  rw [ok,LaneEndPayment.Receipt] at facts
  obtain ⟨_,y,matchPay,out,_⟩ := facts
  rw [paidOk] at matchPay
  cases matchPay
  exact ⟨u,v,fr,op.trans ok,⟨j,lo,hi,eq,out⟩,lay.size,stable _ _ _ _ _ _ ok,cap,paidOk⟩

theorem refused (yes : request e find (record s p xs 3) (tail s p xs) = some cash)
    (no : ¬ LaneEndPayment.permitted (record s p xs 3) cash atoms.toNat) :
    ∃ code v, debit p xs n pid atoms t = .err code v ∧ (code = 6013 ∨ code = 6010) ∧
      traceOf v = traceOf t ∧ OwnerReceipt.visible t (.err code v) = t := by
  obtain ⟨j,u,_,_,_,fr,op,lay⟩ := found h ctx positive yes
  obtain ⟨c,v,err,_⟩ := (LaneEndPayment.refused lay positive).mp no
  have facts := LaneEndPayment.receipt lay positive
  rw [err,LaneEndPayment.Receipt] at facts
  exact ⟨c,v,op.trans err,facts.2.1,facts.2.2.1.trans fr.trace,rfl⟩

end Program.LaneEndCharge
