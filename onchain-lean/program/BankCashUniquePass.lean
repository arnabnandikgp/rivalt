import BankCashUniqueScan

namespace Program.BankCashUniquePass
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
open BankCashUniqueScan

def ValidTail (a : Raw) (xs : List SerializedAccSpec) :=
  Clear a ∨ 73 < xs.length ∨ BankCashUniqueScan.Distinct xs

noncomputable def flag (a : Raw) (xs : List SerializedAccSpec) : Ptr :=
  if Clear a ∨ 73 < xs.length then 0 else BankWitnessFlag.extra xs 8 (xs.length-9) 0

theorem none (a : Raw) (full : BankWitnessFlag.Full xs 8 (xs.length-9)) :
    flag a xs = 0 := by
  simp [flag,BankWitnessFlag.extra,full]

theorem required (busy : ¬ Clear a) (cap : xs.length ≤ 73) :
    flag a xs = 0 ↔ BankWitnessFlag.Full xs 8 (xs.length-9) := by
  simp [flag,busy,Nat.not_lt.mpr cap,BankWitnessFlag.extra]

theorem pass (h : BankObserved.Input s p xs len) (f : Frame s t used)
    (lo : 9 ≤ xs.length) (im : OwnerProof.MarginImage t (AccountView.dataPtr x.m) a)
    (tok : x.tok = accPtr p xs 8) (free : BankWithdrawalStart.idle a) :
    CashSigned.witnesses x.m x.tok (UInt64.ofNat xs.length) t =
      if _ : ValidTail a xs then .ok (flag a xs) t else .err 6008 t := by
  have exactLen : (UInt64.ofNat xs.length).toNat = xs.length := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64]
  have good : (UInt64.ofNat xs.length ≤ 73) ↔ xs.length ≤ 73 := by
    rw [UInt64.le_iff_toNat_le,exactLen];rfl
  have bound : 8+(xs.length-9) < xs.length := by omega
  rw [CashSigned.witnesses]
  by_cases cap : xs.length ≤ 73
  · rw [ite_eq_left (good.mpr cap)]
    simp only [Bind.bind,SolanaM.bind,loadU32,rawLoadU32,CashFlat.decision im free]
    by_cases flat : Clear a
    · rw [dite_eq_left (show ValidTail a xs from .inl flat),(CashFlat.clear a).mpr flat,flag,ite_eq_left (show Clear a ∨ 73 < xs.length from .inl flat)]
      rfl
    have off : Venue.Owner.clear a = false :=
      Bool.eq_false_iff.mpr (fun t => flat ((CashFlat.clear _).mp t))
    have less : UInt64.ofNat xs.length - 9 = UInt64.ofNat (xs.length-9) := by
      have w := congrArg UInt64.ofNat (Nat.sub_add_cancel lo)
      rw [UInt64.ofNat_add,show UInt64.ofNat 9 = 9 by rfl] at w
      rw [← w,UInt64.add_sub_cancel]
    rw [off,tok,less]
    have eq : ValidTail a xs ↔ BankCashUniqueScan.Distinct xs := by
      simp [ValidTail,flat,Nat.not_lt.mpr cap]
    by_cases d : BankCashUniqueScan.Distinct xs
    · rw [dite_eq_left (eq.mpr d)]
      have done := outcome (seen := 0) h f bound
      unfold BankCashUniqueScan.Distinct at d
      rw [dite_eq_left d] at done
      rw [flag,ite_eq_right (not_or.mpr ⟨flat,Nat.not_lt.mpr cap⟩)]
      exact done
    · rw [dite_eq_right (fun a => d (eq.mp a))]
      have done := outcome (seen := 0) h f bound
      unfold BankCashUniqueScan.Distinct at d
      rw [dite_eq_right d] at done
      exact done
  rw [ite_eq_right (fun le => cap (good.mp le)),dite_eq_left (show ValidTail a xs from
    .inr (.inl (Nat.lt_of_not_ge cap))),flag,ite_eq_left (show Clear a ∨ 73 < xs.length from .inr (Nat.lt_of_not_ge cap))]
  rfl

end Program.BankCashUniquePass
