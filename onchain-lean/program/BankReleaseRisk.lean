import BankReleaseExec

namespace Program.BankReleaseRisk
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck
variable {e : Governance.Env} {o d m ip a rr l : Raw} {own dom ma pos lay rec lg pid : Ptr}

open BankReleaseRecords BankReleaseScratch

def check (pos lay dom : Ptr) : SolanaM Unit := do
  requireKeyEq (AccountView.dataPtr lay+10) (AccountView.keyPtr dom)
  SolanaM.require ((← loadU32 (AccountView.dataPtr lay) 42) ==
    (← loadU32 (AccountView.dataPtr pos) 53)) 6021

def rule (e : Governance.Env) (d ip a rr : Raw) :=
  Registry.layoutOK e a ∧ (key a 10 = d.account.key ∧ field a 42 4 = field ip 53 4) ∧
    BankReleaseExec.rule e d ip a rr

theorem aligned (po : Image s pos ip) (la : Image s lay a)
    (domain : Address.Stored s (AccountView.keyPtr dom) d.account.key)
    (ps : ip.data.length = 157) (ls : a.data.length = 64) :
    check pos lay dom s = .ok () t ↔ (key a 10 = d.account.key ∧ field a 42 4 = field ip 53 4) ∧
      t = s := by
  have root : readPubkey s (AccountView.dataPtr lay+10) = readPubkey s (AccountView.keyPtr dom) ↔
      key a 10 = d.account.key := linked la domain 10 (by omega)
  have market : s.readU32 (AccountView.dataPtr lay+42) = s.readU32 (AccountView.dataPtr pos+53) ↔
      field a 42 4 = field ip 53 4 := by
    rw [eq_comm,RegisterPositionGuard.market la.bytes po.bytes ls ps,eq_comm]
  simp [check,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,root,and_assoc]
  grind

theorem checked (rc : Image s rec rr) (po : Image s pos ip) (la : Image s lay a)
    (domain : Address.Stored s (AccountView.keyPtr dom) d.account.key)
    (prog : Address.Stored s pid e.runtime.clearing)
    (rs : rr.data.length = 124) (ps : ip.data.length = 157) (ls : a.data.length = 64)
    (room : 184 ≤ s.stackSp.toNat) (ans : Derives e a [Creation.seed "risk_layout",field a 42 4]
      (RegisterLookup.layoutResult s lay pid))
    (exec : ∀ u, Register.layout lay pid s = .ok () u → Derives e rr (BankReleaseExec.seeds ip)
      (BankReleaseExec.response u pos rec pid)) :
    Spec s (Release.records pos lay rec dom pid s) 184 (rule e d ip a rr) := by
  have parts : Release.records pos lay rec dom pid =
      (do Register.layout lay pid;check pos lay dom;BankReleaseExec.inspect pos lay rec dom pid) := by
    simp only [splitRecords,check,BankReleaseExec.inspect,GovernRole.assoc]
  rw [parts]
  refine combine (b := 88) (RegisterGuard.layout ⟨la,prog,ls,by omega,ans⟩) ?_
  intro u step f
  apply before (fun _ => aligned (after po f) (after la f) (keyAfter domain f) ps ls)
  exact BankReleaseExec.checked (after rc f) (after po f) (after la f) (keyAfter domain f)
    (keyAfter prog f) rs ps ls (by have := f.level;omega) (exec u step)

end Program.BankReleaseRisk
