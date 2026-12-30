import BankCashView

namespace Program.BankCashOrder
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
variable (h : Profile s p xs len r keys w) (cnt : 9 ≤ xs.length) (sh : Shape xs (receiver s p xs len))
include h cnt sh
open CpiInvokeAuto

theorem order : CashReturn.Order (layout p xs len) := by
  have get (i : Nat) (lt : i < 9) := BankFundSpace.slot h.wire (i := i) (by omega) (original sh lt)
  obtain ⟨_,_,_,md,mk,_⟩ := get 2 (by decide)
  obtain ⟨_,_,_,ld,_,_⟩ := get 3 (by decide)
  obtain ⟨_,_,_,vd,_,_⟩ := get 6 (by decide)
  obtain ⟨_,_,_,wd,wk,_⟩ := get 7 (by decide)
  have step (i j : Nat) (lt : i < j) (le : j < 9) :=
    BankFundSpace.prior h.wire lt (by omega) (original sh (by omega))
  have ml := step 2 3 (by decide) (by decide)
  have lv := step 3 6 (by decide) (by decide)
  have vw := step 6 7 (by decide) (by decide)
  have ne : accPtr p xs 2 ≠ accPtr p xs 7 := by
    intro eq
    have := congrArg UInt64.toNat eq
    omega
  refine ⟨ne,?_,?_,?_,?_,?_⟩ <;> simp only [CashRoute.slots] <;> omega

theorem window (hi : i < 9) : AccWindow (accPtr p xs i) := by
  obtain ⟨_,lo,_,_,hi⟩ := BankLayout.slot h.wire.wire
    (BankTable.member (i := i) (by omega)) (original sh hi)
  exact AccWindow.of_inAccMem88 ⟨Nat.le_trans (show STACK_MEM_HI.toNat ≤ ACC_MEM_LO.toNat by decide) lo,
    by omega⟩

theorem space : CashStage.Space s (layout p xs len) ∧ CashPayout.Space s (layout p xs len) := by
  have room := h.room
  have live := fun i => @window s p len xs r keys i w h cnt sh
  constructor
  · refine ⟨by omega,h.top,h.aligned,?_⟩
    simp only [CashPacket.views,CashStage.deposit,CashRoute.slots,List.mem_cons,
      List.not_mem_nil,or_false]
    rintro a (rfl|rfl|rfl|rfl) <;> exact live _ (by decide)
  · refine ⟨room,h.top,h.aligned,?_⟩
    simp only [CashPacket.views,CashSigner.signed,CashRoute.slots,List.mem_cons,
      List.not_mem_nil,or_false]
    rintro a (rfl|rfl|rfl|rfl) <;> exact live _ (by decide)

end Program.BankCashOrder
