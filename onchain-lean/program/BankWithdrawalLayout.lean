import BankWithdrawalIndex

namespace Program.BankWithdrawalLayout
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
open BankWithdrawalIndex
variable (tab : BankTable.Table s p xs len)

def zone (tab : BankTable.Table s p xs len) (keys : Nat → Key) : Layout where
  ptr := ptr p xs keys
  size := extent xs keys
  base := (accPtr p xs 9).toNat
  low := by
    intro k live
    obtain ⟨i,eq,lo,hi,_⟩ := assigned live
    rw [ptr,eq]
    have offset := (BankTable.bound tab hi).data
    have before := BankRegion.order tab lo (Nat.le_of_lt hi)
    dsimp only
    omega
  apart := by
    intro k l pool live ne
    obtain ⟨i,eq,_,hi,a⟩ := assigned (show 0 < extent xs keys k by omega)
    obtain ⟨j,hit,_,hj,b⟩ := assigned live
    simp only [extent,eq] at pool
    simp only [ptr,eq,hit,extent]
    have d := (BankTable.bound tab hi).data
    have e := (BankTable.bound tab hj).data
    rcases Nat.lt_trichotomy i j with lt|lt|lt
    · have f := BankRegion.ends tab hi lt (Nat.le_of_lt hj)
      change (AccountView.dataPtr (accPtr p xs i)).toNat+_ ≤ _ at f
      omega
    · subst j
      exact (ne (b.symm.trans a)).elim
    · have f := BankRegion.ends tab hj lt (Nat.le_of_lt hi)
      change (AccountView.dataPtr (accPtr p xs j)).toNat+_ ≤ _ at f
      omega

include tab

theorem identity (canon : BankAlias.Canonical xs keys) (lo : 9 ≤ i) (hi : i < xs.length) :
    let a := BankTable.record s p xs i
    (zone tab keys).ptr a.account.key = AccountView.dataPtr (accPtr p xs i) ∧
    (zone tab keys).size a.account.key = a.data.length := by
  have eq : (BankTable.record s p xs i).account.key = keys i := canon.named i hi (tab.original _ hi)
  dsimp only
  rw [eq,BankTable.size]
  simp only [zone,ptr,extent,exactIndex ((BankAlias.distinct canon).mp tab.original) lo hi,and_self]

theorem sized (canon : BankAlias.Canonical xs keys) : Sized (zone tab keys) (tailRows s p xs) := by
  intro a mem
  obtain ⟨i,idx,rfl⟩ := List.mem_map.mp mem
  obtain ⟨k,lt,rfl⟩ := List.mem_range'.mp idx
  simp only [Nat.one_mul]
  exact (identity tab canon (by omega) (by omega)).2

end Program.BankWithdrawalLayout
