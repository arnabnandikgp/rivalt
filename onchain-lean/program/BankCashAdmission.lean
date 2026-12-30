import BankCashOrder

namespace Program.BankCashAdmission
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open CashEffects

def Service (s : SvmState) (x : Slots) (y : Rows) (n : Ptr) (w : Bool) : Prop :=
  if w then CashPayout.Bank s x y n else CashSPL.Bank s x y n

abbrev units (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  CashDecoded.amount (args s p xs len)

structure Contract (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (r : Runtime) (keys : Nat → Key) (w : Bool) : Prop extends Profile s p xs len r keys w where
  bank : Shape xs (receiver s p xs len) →
    Service s (layout p xs len) (dataRows s p xs) (units s p xs len) w

variable (h : Profile s p xs len r keys w) (cnt : 9 ≤ xs.length) (sh : Shape xs (receiver s p xs len))
include h cnt sh in
theorem admission :
    GovernCheck.Spec s (inspect (layout p xs len) s) 424 (Allowed r (dataRows s p xs)) :=
  CashAdmission.checked (linked h cnt sh) (h.addr sh) (by have := h.room;omega)

include h cnt sh in
theorem ordinary (yes : Allowed r (dataRows s p xs)) :
    CashProjection.Ordinary (dataRows s p xs) := by
  obtain ⟨v,a⟩ := yes.2.2.2.2.2.2.1
  exact ⟨BankCashView.distinct h cnt sh,a.2.2.2.2.2,v.2.2.2.2.2,(linked h cnt sh).l.dataAccount⟩

include cnt sh in
theorem applied (c : Contract s p xs len r keys w)
    (pre : inspect (layout p xs len) s = .ok () t) :
    FundSpec.Spec t (CashRoute.scalar (layout p xs len) (units s p xs len) w)
      (∃ out, Finished (dataRows s p xs) (units s p xs len) w s.slot out)
      (fun u => ∃ out, Finished (dataRows s p xs) (units s p xs len) w s.slot out ∧
        Effect s u (layout p xs len) (dataRows s p xs) (units s p xs len) w out) := by
  have check := admission c.toProfile cnt sh
  have yes := check.iff.mp ⟨_,pre⟩
  have auth := ((CashProjection.authorized r (ordinary c.toProfile cnt sh yes)).mp yes).2
  have im := linked c.toProfile cnt sh
  have space := BankCashOrder.space c.toProfile cnt sh
  have frame := check.frame _ pre
  apply CashScalar.applied im (BankCashOrder.order c.toProfile cnt sh) frame auth yes.2.2.2.2.2.2.1
  have bank := c.bank sh
  cases w
  · exact fun ready => CashSPL.transferRule im space.1 frame pre ready bank
  · exact CashPayout.transferRule im space.2 frame pre bank

end Program.BankCashAdmission
