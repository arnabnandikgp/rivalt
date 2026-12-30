import BankReleaseLinks

namespace Program.BankReleaseExec
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck
variable {e : Governance.Env} {o d m ip a rr l : Raw} {own dom ma pos lay rec lg pid : Ptr}

open BankReleaseRecords BankReleaseScratch

open BankReleaseLinks

def seeds (ip : Raw) := [Creation.seed "exec",asBytes ip.account.key]

def response (s : SvmState) (pos rec pid : Ptr) :=
  target (execArgs s pos rec) (s.stackSp-88) 3 pid 56

def rule (e : Governance.Env) (d ip a rr : Raw) :=
  Governance.record e rr (seeds ip) 124 [133,201,182,206,224,111,45,168] ∧
    rr.account.writable ∧ Linked d ip a rr

def inspect (pos lay rec dom pid : Ptr) : SolanaM Unit := do
  Govern.record rec pid 124 0xa82d6fe0ceb6c985 6023
  requireWritable rec
  execKey pos rec pid
  links pos lay rec dom

theorem checked (rc : Image s rec rr) (po : Image s pos ip) (la : Image s lay a)
    (domain : Address.Stored s (AccountView.keyPtr dom) d.account.key)
    (prog : Address.Stored s pid e.runtime.clearing)
    (rs : rr.data.length = 124) (ps : ip.data.length = 157) (ls : a.data.length = 64)
    (room : 88 ≤ s.stackSp.toNat) (ans : Derives e rr (seeds ip) (response s pos rec pid)) :
    Spec s (inspect pos lay rec dom pid s) 88 (rule e d ip a rr) := by
  have head (t : SvmState) := GovernInput.record (e := e) (t := t)
    rc prog 124 0xa82d6fe0ceb6c985 rs (by omega) 6023
  have wr (t : SvmState) : requireWritable rec Err.invalidAccountData s = .ok () t ↔
      rr.account.writable = true ∧ t = s := by
    rw [requireWritable_ok_iff,rc.writable]
  obtain ⟨top,f,quiet⟩ := execSetup room pos rec
  have key : Spec s (execKey pos rec pid s) 88
      (e.derive (seeds ip) = some (rr.account.key,byte rr 9)) :=
    GovernCheck.address (pid := pid) (count := 3) (off := 56) rc f
      (by change (s.stackSp-88).toNat+56+32 ≤ _;omega) top quiet ans
  have last (u : SvmState) (_ : execKey pos rec pid s = .ok () u) (g : Frame s u 88) :
      Spec u (links pos lay rec dom u) 0 (Linked d ip a rr) :=
    asSpec fun _ => BankReleaseLinks.checked (after rc g) (after po g) (after la g)
      (keyAfter domain g) rs ps ls
  apply GovernCheck.change (before head (before wr (combine key last)))
  rw [rule,GovernContract.record_iff,GovernContract.Record]
  constructor
  · rintro ⟨⟨pr,b,len,tag,v⟩,w,der,rest⟩
    exact ⟨⟨pr,b,len,tag,v,der⟩,w,rest⟩
  · rintro ⟨⟨pr,b,len,tag,v,der⟩,w,rest⟩
    exact ⟨⟨pr,b,len,tag,v⟩,w,der,rest⟩

end Program.BankReleaseExec
