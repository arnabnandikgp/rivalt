import BankCashAliases

namespace Program.BankWitnessKeys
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
open BankCashAliases

def Distinct (keys : Nat → Key) (n : Nat) :=
  ∀ i, i < n → ∀ j, 9 ≤ j → j < i → keys j ≠ keys i

theorem earliest (first : First xs keys) (hi : i < xs.length) (fit : xs.length ≤ 255)
    (rep : ∃ j, j < i ∧ keys j = keys i) :
    ∃ k, k < i ∧ keys k = keys i ∧ (∀ j, j < k → keys j ≠ keys i) ∧
      (marker xs i).toNat = k ∧ marker xs i ≠ 255 := by
  obtain ⟨j,lt,same⟩ := rep
  induction j using Nat.strongRecOn with
  | ind j ih =>
    by_cases ok : ∀ k, k < j → keys k ≠ keys i
    · have digit : (marker xs i).toNat = j := by
        rw [first _ hi _ lt same ok,UInt8.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
      exact ⟨j,lt,same,ok,digit,fun eq => by rw [eq,show (255:UInt8).toNat=255 by rfl] at digit;omega⟩
    apply Classical.byContradiction
    intro no
    exact ok fun k hk hit => no (ih k hk (by omega) hit)

theorem referenced (first : First xs keys) (canon : BankAlias.Canonical xs keys)
    (hi : i < xs.length) (fit : xs.length ≤ 255) (dup : marker xs i ≠ 255) :
    (marker xs i).toNat < i ∧ keys (marker xs i).toNat = keys i := by
  have flag : (descriptor xs i).isDup = true := by
    cases d : (descriptor xs i).isDup
    · exact (dup (by simp [marker,d])).elim
    · rfl
  obtain ⟨k,lt,eq,_,id,_⟩ := earliest first hi fit ((canon.repeated _ hi).mp flag)
  rw [id]
  exact ⟨lt,eq⟩

theorem keysMatch (first : First xs keys) (canon : BankAlias.Canonical xs keys)
    (fit : xs.length ≤ 255) :
    BankCashUniqueScan.Distinct xs ↔ Distinct keys xs.length := by
  constructor
  · intro fresh i hi j lo lt eq
    obtain ⟨k,_,old,prior,digit,dup⟩ := earliest first hi fit ⟨j,lt,eq⟩
    obtain ⟨small,_,clear⟩ := fresh i (by omega) (by omega) dup
    have early := UInt8.lt_iff_toNat_lt.mp small
    rw [show (9:UInt8).toNat = 9 by rfl] at early
    have same := first j (by omega) k (by omega) (old.trans eq.symm)
      (fun a ha h => prior a ha (h.trans eq))
    apply clear j (by omega) lt
    rw [same,← digit,UInt8.ofNat_toNat]
  · intro unique i ge hi dup
    obtain ⟨lt,eq⟩ := referenced first canon (i := i) (by omega) fit dup
    have low : (marker xs i).toNat < 9 := by
      by_cases early : (marker xs i).toNat < 9
      · exact early
      exact (unique _ (by omega) _ (by omega) lt eq).elim
    refine ⟨UInt8.lt_iff_toNat_lt.mpr low,by simp,?_⟩
    intro j lo before same
    have hit := (referenced first canon (i := j) (by omega) fit (by rw [same];exact dup)).2
    rw [same] at hit
    exact unique i (by omega) j (by omega) before (hit.symm.trans eq)

end Program.BankWitnessKeys
