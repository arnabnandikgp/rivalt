import BankReleasePrefix

namespace Program.BankReleaseWitness
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck BankReleaseWire
variable {e : Governance.Env} {b : ReleaseRoute.Slots}

open BankReleaseTable
variable {a : Accounts}

open BankReleaseAdmission BankReleaseAuthority

open BankReleasePrefix
open BankWithdrawalTable (segment)
open BankWithdrawalSlot
variable {m : Nat} {ctx count cursor : Ptr}

def witnesses (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  segment s p xs 7 (xs.length-7)

def headRows (a : Accounts) := [a.owner,a.domain,a.margin,a.pos,a.risk,a.exec,a.ledger]

theorem full (lo : 7 ≤ xs.length) :
    records s p xs = headRows (rows s p xs) ++ witnesses s p xs := by
  rw [records,List.range_eq_range']
  have eq : List.range' 0 xs.length = List.range' 0 7 ++ List.range' 7 (xs.length-7) := by
    rw [← show 0+7=7 by rfl,List.range'_append_1]
    congr 1
    omega
  rw [eq,List.map_append]
  rfl

theorem length : (witnesses s p xs).length = xs.length - 7 := by simp [witnesses,segment]

def Data (xs : List SerializedAccSpec) := ∀ j, 7 ≤ j → j < xs.length → (descriptor xs j).isExecutable = 0

theorem unique (canon : BankAlias.Canonical xs keys) (distinct : BankAlias.Distinct keys xs.length)
    (data : Data xs) (lo : 7 ≤ xs.length) :
    ((witnesses s p xs).map (·.account.key)).Nodup :=
  BankWithdrawalTable.nodup
    ⟨(BankAlias.distinct canon).mpr distinct,fun j ge => data j (by omega)⟩ canon (by omega)

theorem table (h : BankObserved.Input s p xs len) (orig : BankOriginal.Unique xs)
    (data : Data xs) (f : Frame s t used) (lo : 7 ≤ i) (hi : i+m ≤ xs.length) :
    CollectTable.Table t (accPtr p xs i) (segment s p xs i m) := by
  induction m generalizing i with
  | zero => trivial
  | succ m ih =>
    have idx : i < xs.length := by omega
    have mark := orig _ idx
    rw [segment,List.range'_succ,List.map_cons,CollectTable.Table,
      BankWithdrawalSlot.following h idx mark f]
    exact ⟨CollectTable.moved (stable h f) (BankWithdrawalSlot.image h idx mark (data i lo idx)),
      limit h idx mark,ih (by omega) (by omega)⟩

end Program.BankReleaseWitness
