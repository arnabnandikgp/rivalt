import BankOriginal

namespace Program.BankContractBody
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open GovernInput BankTable
variable {u v : SvmState} {q pid width tag code : Ptr} {used : Nat} {e : Governance.Env}
open BankObserved
open OwnerScratch OwnerEvents GovernLookup
open BankParents
open BankBody BankAdminCount
open BankOriginal BankAuthority

variable {seeds : List Bytes} {disc ix : Bytes} {out : GovernContract.Result}
    (id : BankWire.program s p xs len = e.runtime.clearing) (unique : Unique xs)
include id unique

theorem field (idx : i < xs.length)
    (r : GovernContract.Record e (row s p xs i) seeds n disc) :
    Field xs i n (receiver s p xs len) := by
  have owner : identity (descriptor xs i).owner = e.runtime.clearing := r.1
  exact ⟨unique i idx,BankTable.size.symm.trans r.2.2.1,
    BankWire.same.mp (owner.trans id.symm)⟩

theorem parents (many : 3 ≤ xs.length)
    (r : GovernContract.Root e (row s p xs 0) (row s p xs 1) (row s p xs 2)) :
    Parents xs (receiver s p xs len) :=
  ⟨unique 0 (by omega),bne_iff_ne.mp r.1,field id unique (by omega) r.2.1,
    field id unique (by omega) r.2.2.2⟩

theorem pair (many : 5 ≤ xs.length)
    (r : GovernContract.Pair e (row s p xs 2) (row s p xs 3) (row s p xs 4)) :
    Markets xs (receiver s p xs len) :=
  ⟨field id unique (by omega) r.2.2.2.2.1,field id unique (by omega) r.2.2.2.2.2⟩

theorem body (rule : GovernContract.Contract e (GovernArgs.arguments (message s p xs len)) (records s p xs) out) :
    Body xs (receiver s p xs len) := by
  have form := BankAdminForm.contract (len := len) (length ..) rule
  rw [BankTable.count] at form
  rcases form with ⟨count,_⟩ | ⟨count,_⟩ | ⟨count,_⟩ | ⟨count,_⟩
  · rw [BankGovern.four count] at rule
    obtain ⟨root,_,_,role,_⟩ := rule
    exact ⟨parents id unique (by omega) root,.inl ⟨count,field id unique (by omega) role⟩⟩
  · rw [BankGovern.five count] at rule
    exact ⟨parents id unique (by omega) rule.1,.inr ⟨pair id unique (by omega) rule.2.1,.inl count⟩⟩
  · rw [BankGovern.five count] at rule
    exact ⟨parents id unique (by omega) rule.1,.inr ⟨pair id unique (by omega) rule.2.1,.inl count⟩⟩
  · rw [BankGovern.six count] at rule
    obtain ⟨root,terms,_,_,risk,_⟩ := rule
    exact ⟨parents id unique (by omega) root,.inr ⟨pair id unique (by omega) terms,
      .inr ⟨count,field id unique (by omega) risk⟩⟩⟩

end Program.BankContractBody
