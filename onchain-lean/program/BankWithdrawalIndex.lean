import BankWithdrawalBook

namespace Program.BankWithdrawalIndex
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
open CollectSearch
variable {bs : List Raw}
open BankWithdrawalTable
variable {e : Governance.Env} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
open CollectPoolLocator
variable {key : Key}

def locate (xs : List SerializedAccSpec) (keys : Nat → Key) (key : Key) :=
  (List.range' 9 (xs.length-9)).find? (fun i => keys i == key)

def ptr (p : Ptr) (xs : List SerializedAccSpec) (keys : Nat → Key) (key : Key) :=
  match locate xs keys key with
  | none => 0
  | some i => AccountView.dataPtr (accPtr p xs i)

def extent (xs : List SerializedAccSpec) (keys : Nat → Key) (key : Key) :=
  match locate xs keys key with
  | none => 0
  | some i => (descriptor xs i).dataLen.toNat

theorem found (eq : locate xs keys key = some i) : 9 ≤ i ∧ i < xs.length ∧ keys i = key := by
  have idx := List.mem_of_find?_eq_some eq
  obtain ⟨k,lt,atIdx⟩ := List.mem_range'.mp idx
  simp only [Nat.one_mul] at atIdx
  have same := List.find?_some eq
  exact ⟨by omega,by omega,beq_iff_eq.mp same⟩

theorem exactIndex (dist : BankAlias.Distinct keys xs.length)
    (lo : 9 ≤ i) (hi : i < xs.length) : locate xs keys (keys i) = some i := by
  cases hit : locate xs keys (keys i) with
  | none =>
    have inside : i ∈ List.range' 9 (xs.length-9) :=
      List.mem_range'.mpr ⟨i-9,by omega,by simp;omega⟩
    have no := List.find?_eq_none.mp hit i inside
    simp at no
  | some j =>
    obtain ⟨_,lt,eq⟩ := found hit
    rcases Nat.lt_trichotomy i j with a|a|a
    · exact (dist j lt i a eq.symm).elim
    · rw [a]
    · exact (dist i hi j a eq).elim

theorem assigned (keep : 0 < extent xs keys key) :
    ∃ i, locate xs keys key = some i ∧ 9 ≤ i ∧ i < xs.length ∧ keys i = key := by
  cases hit : locate xs keys key with
  | none => simp [extent,hit] at keep
  | some i => exact ⟨_,rfl,found hit⟩

end Program.BankWithdrawalIndex
