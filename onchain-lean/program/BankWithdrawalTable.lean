import BankWithdrawalSlot

namespace Program.BankWithdrawalTable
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
open BankWithdrawalSlot

def segment (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i m : Nat) :=
  (List.range' i m).map (BankTable.record s p xs)

def tailRows (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  segment s p xs 9 (xs.length-9)

theorem full (lo : 9 ≤ xs.length) :
    records s p xs = rows (dataRows s p xs) ++ tailRows s p xs := by
  rw [records,List.range_eq_range']
  have eq : List.range' 0 xs.length = List.range' 0 9 ++ List.range' 9 (xs.length-9) := by
    rw [← show 0+9=9 by rfl,List.range'_append_1]
    congr 1
    omega
  rw [eq,List.map_append]
  rfl

theorem length : (tailRows s p xs).length = xs.length - 9 := by simp [tailRows,segment]

structure Witness (xs : List SerializedAccSpec) : Prop where
  original : BankOriginal.Unique xs
  passive : ∀ j, 9 ≤ j → j < xs.length → (descriptor xs j).isExecutable = 0

variable (h : BankObserved.Input s p xs len) (valid : Witness xs)

include valid in
theorem nodup (canon : BankAlias.Canonical xs keys) (hi : i+m ≤ xs.length) :
    ((segment s p xs i m).map (·.account.key)).Nodup := by
  induction m generalizing i with
  | zero => simp [segment]
  | succ m ih =>
    rw [segment,List.range'_succ,List.map_cons,List.map_cons,List.nodup_cons]
    refine ⟨?_,ih (i := i+1) (by omega)⟩
    intro mem
    obtain ⟨x,hx,key⟩ := List.mem_map.mp mem
    obtain ⟨j,hj,rfl⟩ := List.mem_map.mp hx
    obtain ⟨k,hk,rfl⟩ := List.mem_range'.mp hj
    simp only [Nat.one_mul] at key
    have a := canon.named i (by omega) (valid.original _ (by omega))
    have b := canon.named (i+1+k) (by omega) (valid.original _ (by omega))
    exact (BankAlias.distinct canon).mp valid.original (i+1+k) (by omega) i (by omega)
      (a.symm.trans (key.symm.trans b))

include h valid in
theorem table (f : Frame s t used) (lo : 9 ≤ i) (hi : i+m ≤ xs.length) :
    CollectTable.Table t (accPtr p xs i) (segment s p xs i m) := by
  induction m generalizing i with
  | zero => trivial
  | succ m ih =>
    have idx : i < xs.length := by omega
    have orig := valid.original _ idx
    rw [segment,List.range'_succ,List.map_cons,CollectTable.Table,
      BankWithdrawalSlot.following h idx orig f]
    exact ⟨CollectTable.moved (stable h f) (BankWithdrawalSlot.image h idx orig (valid.passive i lo idx)),
      limit h idx orig,ih (by omega) (by omega)⟩

end Program.BankWithdrawalTable
