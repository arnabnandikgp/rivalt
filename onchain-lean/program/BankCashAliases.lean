import BankCashRemaining

namespace Program.BankCashAliases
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
open BankCashRemaining

/- The ABI records the *first* equal key in a duplicate slot. Canonical
alone certifies repetition but does not identify the index byte. -/
def First (xs : List SerializedAccSpec) (keys : Nat → Key) :=
  ∀ i, i < xs.length → ∀ j, j < i → keys j = keys i →
    (∀ k, k < j → keys k ≠ keys i) → marker xs i = UInt8.ofNat j

def NoWriter (keys : Nat → Key) (count : Nat) :=
  ∀ i, 9 ≤ i → i < count → ∀ j, BankCashImage.writes j → keys i ≠ keys j

theorem writer (j : Nat) (le : j < 255) : Blocked (UInt8.ofNat j) ↔ BankCashImage.writes j := by
  have eq : (UInt8.ofNat j).toNat = j := by
    rw [UInt8.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  unfold Blocked BankCashImage.writes
  simp only [← UInt8.toNat_inj,eq]
  rfl

theorem clean (first : First xs keys) (canonical : BankAlias.Canonical xs keys)
    (fit : Fits xs) (sh : Shape xs (receiver s p xs len)) :
    Clean xs ↔ NoWriter keys xs.length := by
  have bound := fit.2
  constructor
  · intro good i lo hi j write eq
    have small : j < 9 := by unfold BankCashImage.writes at write;omega
    have prior : ∀ k, k < j → keys k ≠ keys i := by
      intro k lt same
      have dup := (canonical.repeated j (by omega)).mpr ⟨k,lt,same.trans eq⟩
      rw [BankCashShape.original sh small] at dup
      contradiction
    apply good i lo hi
    rw [first _ hi _ (by omega) eq.symm prior]
    exact (writer j (by omega)).mpr write
  · intro no i lo hi bad
    cases dup : (descriptor xs i).isDup
    · rw [marker,ite_eq_right (by simp [dup])] at bad
      exact (show ¬ Blocked ABI.nonDupMarker by unfold Blocked;decide) bad
    obtain ⟨j,lt,same⟩ := (canonical.repeated _ hi).mp dup
    have least (a : Nat) (small : a < i) (eq : keys a = keys i) :
        ∃ k, k < i ∧ keys k = keys i ∧ ∀ l, l < k → keys l ≠ keys i := by
      induction a using Nat.strongRecOn with
      | ind a ih =>
        by_cases mini : ∀ l, l < a → keys l ≠ keys i
        · exact ⟨a,small,eq,mini⟩
        apply Classical.byContradiction
        intro none
        exact mini fun l prior same => none (ih l prior (by omega) same)
    obtain ⟨k,pre,id,low⟩ := least j lt same
    rw [first _ hi _ pre id low] at bad
    exact no _ lo hi _ ((writer k (by omega)).mp bad) id.symm

end Program.BankCashAliases
