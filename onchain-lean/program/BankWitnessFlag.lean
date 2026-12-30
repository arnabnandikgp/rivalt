import BankCashUnique

namespace Program.BankWitnessFlag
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

open BankCashUnique

def Full (xs : List SerializedAccSpec) (i m : Nat) :=
  ∀ j, i < j → j ≤ i+m → marker xs j = 255

noncomputable def extra (xs : List SerializedAccSpec) (i m : Nat) (seen : Ptr) : Ptr :=
  if seen = 0 ∧ Full xs i m then 0 else 1

theorem nil : extra xs i 0 seen = if seen == 0 then 0 else 1 := by
  have full : Full xs i 0 := by intro j lo hi;omega
  simp [extra,full]

theorem skip (orig : marker xs (i+1) = 255) :
    extra xs i (m+1) seen = extra xs (i+1) m seen := by
  have iff : Full xs i (m+1) ↔ Full xs (i+1) m := by
    constructor
    · exact fun h j lo hi => h j (by omega) (by omega)
    · intro h j lo hi
      by_cases eq : j = i+1
      · exact eq.symm ▸ orig
      exact h _ (by omega) (by omega)
  simp only [extra,iff]

theorem marked (small : marker xs (i+1) < 9) :
    extra xs i (m+1) seen =
      extra xs (i+1) m (seen ||| (1 <<< (marker xs (i+1)).toUInt64)) := by
  have ne : ¬ Full xs i (m+1) := by
    intro h
    rw [h (i+1) (by omega) (by omega)] at small
    contradiction
  have lt := shifted small
  have low : 2^(marker xs (i+1)).toUInt64.toNat < 2^64 := Nat.pow_lt_pow_right (by decide) lt
  have nonzero : seen ||| (1 <<< (marker xs (i+1)).toUInt64) ≠ 0 := by
    intro eq
    have bit := congrArg (fun v : Ptr => v.toNat.testBit (marker xs (i+1)).toUInt64.toNat) eq
    rw [UInt64.toNat_or,UInt64.toNat_shiftLeft,Nat.mod_eq_of_lt lt,
      Nat.shiftLeft_eq,show (1:Ptr).toNat = 1 by rfl,Nat.one_mul,Nat.mod_eq_of_lt low,
      UInt64.toNat_zero] at bit
    simp [Nat.testBit_or] at bit
  simp [extra,ne,nonzero]

end Program.BankWitnessFlag
