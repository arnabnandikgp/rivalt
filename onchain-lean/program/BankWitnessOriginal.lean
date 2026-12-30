import BankWitnessRefusal

namespace Program.BankWitnessOriginal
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
variable {z : UInt8} {m : Nat}
open BankWithdrawalCursor
open BankCashMarkers
open scoped Classical
variable {seen : Ptr} {q : UInt8}

open BankCashAliases BankCashRemaining BankWithdrawalPrefix
variable (h : Profile s p xs len r keys true) (first : First xs keys)
    (busy : ¬ Clear (dataRows s p xs).m)

include h first in
theorem distinct (fit : Fits xs) (sh : Shape xs (receiver s p xs len)) :
    BankWitnessFlag.Full xs 8 (xs.length-9) ↔ BankAlias.Distinct keys xs.length := by
  constructor
  · intro full i hi j lt eq
    by_cases small : i < 9
    · have dup := (h.canonical.repeated i hi).mpr ⟨j,lt,eq⟩
      rw [BankCashShape.original sh small] at dup
      contradiction
    obtain ⟨_,_,_,_,_,dup⟩ := BankWitnessKeys.earliest first hi fit.2 ⟨j,lt,eq⟩
    exact dup (full i (by omega) (by omega))
  · intro ok j lo hi
    have orig := (BankAlias.distinct h.canonical).mpr ok
    simp [marker,orig j (by omega)]

include h first busy in
theorem required (ok : CashSigned.entry p s = .ok () post) : BankAlias.Distinct keys xs.length := by
  obtain ⟨_,_,_,full,t,_,⟨fit,_,pre⟩,_⟩ := BankWithdrawalLimit.occupied h busy ok
  have sh := checked h.wire (by have := h.room;omega) fit.1 pre
  exact (distinct h first fit sh).mp full

include h first busy in
theorem refused (dup : ¬ BankAlias.Distinct keys xs.length) :
    ∃ code post, CashSigned.entry p s = .err code post ∧ OwnerReceipt.visible s (CashSigned.entry p s) = s :=
  BankShape.rollback (fun ⟨_,ok⟩ => dup (required h first busy ok))

end Program.BankWitnessOriginal
