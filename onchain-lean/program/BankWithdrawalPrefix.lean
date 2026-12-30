import BankWithdrawalRoute

namespace Program.BankWithdrawalPrefix
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects
open BankCashTerms
open CashRoute
variable {a : Raw} {count : Ptr}
open BankWithdrawalStart
variable (h : Profile s p xs len r keys true)

def Early (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len code : Ptr) (post : SvmState) :=
  (xs.length < 9 ∧ code = Err.notEnoughAccountKeys ∧ post = s) ∨
  (255 < xs.length ∧ code = 6011 ∧ post = s) ∨
  (Fits xs ∧ (inspect (layout p xs len) s = .err code post ∨
    ∃ t, inspect (layout p xs len) s = .ok () t ∧
      len.toNat < 16 ∧ code = Err.invalidInstructionData ∧ post = t))

def Reached (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (t : SvmState) :=
  Fits xs ∧ 16 ≤ len.toNat ∧ inspect (layout p xs len) s = .ok () t

include h

theorem prefixResult :
    (∃ code post, CashSigned.entry p s = .err code post ∧ Early s p xs len code post) ∨
    ∃ t, Reached s p xs len t := by
  obtain ⟨few,many⟩ := limits h.wire.wire
  by_cases low : xs.length < 9
  · exact .inl ⟨_,_,few low,.inl ⟨low,rfl,rfl⟩⟩
  by_cases high : 255 < xs.length
  · exact .inl ⟨_,_,many high,.inr (.inl ⟨high,rfl,rfl⟩)⟩
  have fit : Fits xs := ⟨by omega,by omega⟩
  cases pre : inspect (layout p xs len) s with
  | err c t =>
    refine .inl ⟨c,t,?_,.inr (.inr ⟨fit,.inl pre⟩)⟩
    simp only [BankCashWire.route h.wire h.selector fit,body,Bind.bind,SolanaM.bind,pre]
  | ok a t =>
    cases a
    by_cases wide : 16 ≤ len.toNat
    · exact .inr ⟨t,fit,wide,pre⟩
    have short : SolanaM.require (len >= 16) Err.invalidInstructionData t =
        .err Err.invalidInstructionData t := by
      have less : ¬ (16:Ptr) ≤ len := fun a => wide (UInt64.le_iff_toNat_le.mp a)
      simp [SolanaM.require,less];rfl
    refine .inl ⟨Err.invalidInstructionData,t,?_,.inr (.inr ⟨fit,.inr ⟨t,pre,by omega,rfl,rfl⟩⟩)⟩
    simp only [BankCashWire.route h.wire h.selector fit,body,Bind.bind,SolanaM.bind,pre,short]

theorem active (a : Reached s p xs len t) (held : ¬ idle (dataRows s p xs).m) :
    CashSigned.entry p s = .err 6042 t ∧ OwnerReceipt.visible s (CashSigned.entry p s) = s := by
  rw [BankWithdrawalRoute.route h a.1 a.2.1 a.2.2,
    BankWithdrawalStart.active (BankWithdrawalRoute.margin h a.1.1 a.2.2) held]
  exact ⟨rfl,rfl⟩

end Program.BankWithdrawalPrefix
