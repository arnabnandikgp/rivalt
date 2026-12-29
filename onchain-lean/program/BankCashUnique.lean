import BankCashMarkers

namespace Program.BankCashUnique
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

def Fresh (xs : List SerializedAccSpec) (i m : Nat) (seen : Ptr) :=
  ∀ j, i < j → j ≤ i+m → marker xs j ≠ 255 →
    marker xs j < 9 ∧ ¬ seen.toNat.testBit (marker xs j).toNat ∧
      ∀ k, i < k → k < j → marker xs k ≠ marker xs j

theorem shifted (small : q < 9) : q.toUInt64.toNat < 64 := by
  rw [UInt8.toNat_toUInt64]
  exact Nat.lt_trans (UInt8.lt_iff_toNat_lt.mp small) (by decide)

theorem unused (small : q < 9) :
    (seen &&& (1 <<< q.toUInt64)) = 0 ↔ ¬ seen.toNat.testBit q.toNat := by
  have lt := shifted small
  have low : 2^q.toUInt64.toNat < 2^64 := Nat.pow_lt_pow_right (by decide) lt
  rw [← UInt64.toNat_inj,UInt64.toNat_and,UInt64.toNat_shiftLeft,Nat.mod_eq_of_lt lt,
    Nat.shiftLeft_eq,show (1:Ptr).toNat = 1 by rfl,Nat.one_mul,Nat.mod_eq_of_lt low,
    UInt8.toNat_toUInt64,UInt64.toNat_zero]
  constructor
  · intro eq
    have bit := congrArg (fun v : Nat => v.testBit q.toNat) eq
    simpa [Nat.testBit_and,Nat.testBit_two_pow] using bit
  · intro clear
    apply Nat.eq_of_testBit_eq
    intro j
    by_cases eq : j = q.toNat
    · simp [Nat.testBit_and,eq,clear]
    · simp [Nat.testBit_and,Ne.symm eq]

theorem skip (orig : marker xs (i+1) = 255) :
    Fresh xs i (m+1) seen ↔ Fresh xs (i+1) m seen := by
  constructor
  · intro ok j lo hi ne
    obtain ⟨lt,bit,all⟩ := ok j (by omega) (by omega) ne
    exact ⟨lt,bit,fun k ge h => all k (by omega) h⟩
  · intro ok j lo hi ne
    have gt : i+1 < j := by
      apply Classical.byContradiction
      intro no
      exact ne (by rw [show j=i+1 by omega,orig])
    obtain ⟨lt,bit,all⟩ := ok j gt (by omega) ne
    refine ⟨lt,bit,?_⟩
    intro k ge h
    by_cases eq : k = i+1
    · rw [eq,orig];exact Ne.symm ne
    exact all k (by omega) h

theorem record (tag : marker xs (i+1) = q) (dup : q ≠ 255) :
    Fresh xs i (m+1) seen ↔ q < 9 ∧ (seen &&& (1 <<< q.toUInt64)) = 0 ∧
      Fresh xs (i+1) m (seen ||| (1 <<< q.toUInt64)) := by
  constructor
  · intro ok
    have first := ok (i+1) (by omega) (by omega) (tag ▸ dup)
    rw [tag] at first
    refine ⟨first.1,(unused first.1).mpr first.2.1,?_⟩
    intro j lo hi ne
    obtain ⟨lt,bit,all⟩ := ok j (by omega) (by omega) ne
    refine ⟨lt,?_,fun k ge h => all k (by omega) h⟩
    rw [CollectLookup.shift _ _ (shifted first.1),UInt8.toNat_toUInt64]
    exact not_or.mpr ⟨bit,fun eq => all (i+1) (by omega) lo (tag.trans (UInt8.toNat_inj.mp eq.symm))⟩
  · rintro ⟨lt,zero,ok⟩ j lo hi ne
    by_cases eq : j = i+1
    · rw [eq,tag]
      exact ⟨lt,(unused lt).mp zero,fun k a b => by omega⟩
    obtain ⟨small,bit,all⟩ := ok j (by omega) (by omega) ne
    rw [CollectLookup.shift _ _ (shifted lt),UInt8.toNat_toUInt64] at bit
    refine ⟨small,fun b => bit (.inl b),?_⟩
    intro k ge h
    by_cases head : k = i+1
    · rw [head,tag]
      exact fun a => bit (.inr (congrArg UInt8.toNat a.symm))
    exact all k (by omega) h

end Program.BankCashUnique
