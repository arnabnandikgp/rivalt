import BankReleaseScratch

namespace Program.BankReleaseRecords
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire OwnerScratch
variable {q pid d o pos rec : Ptr}

open BankReleaseScratch

def links (pos q rec d : Ptr) : SolanaM Unit := do
  let a := AccountView.dataPtr q
  let r := AccountView.dataPtr rec
  let ip := AccountView.dataPtr pos
  requireKeyEq (r+10) (AccountView.keyPtr pos) 6023
  requireKeyEq (r+42) (AccountView.keyPtr d)
  SolanaM.require ((← loadU8 r 74) == 0 && (← loadU32 r 75) == (← loadU32 ip 53) &&
    (← loadU16 r 79) < (← loadU16 a 54)) 6023

theorem splitRecords :
    Release.records pos q rec d pid = (do
      Register.layout q pid
      requireKeyEq (AccountView.dataPtr q+10) (AccountView.keyPtr d)
      SolanaM.require ((← loadU32 (AccountView.dataPtr q) 42) ==
        (← loadU32 (AccountView.dataPtr pos) 53)) 6021
      Govern.record rec pid 124 0xa82d6fe0ceb6c985 6023
      requireWritable rec
      execKey pos rec pid
      links pos q rec d : SolanaM Unit) := by
  simp only [Release.records,execKey,links,GovernRole.assoc]

theorem result (room : 184 ≤ s.stackSp.toNat) (ok : Release.records pos q rec d pid s = .ok () t) :
    Checked s q pid 64 ∧ (∃ u, Frame s u 96 ∧ Checked u rec pid 124) ∧ Frame s t 184 := by
  rw [splitRecords] at ok
  simp only [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,requireWritable_ok_iff,
    loadU32,rawLoadU32,SvmStep.ok.injEq,require_ok_iff] at ok
  obtain ⟨_,lay,_,⟨_,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,_,head,_,⟨_,rfl⟩,u,key,check⟩ := ok
  obtain ⟨r,rfl⟩ := BankObserved.header head
  obtain ⟨a,f⟩ := layoutFrame (by omega) lay
  have g := execFrame (by have := f.level;omega) key
  simp [links,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff] at check
  have same : t = u := by grind
  subst t
  exact ⟨a,⟨_,f,r⟩,compose f g⟩

end Program.BankReleaseRecords
