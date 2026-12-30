import BankReleaseAdmission

namespace Program.BankReleaseAuthority
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck BankReleaseWire
variable {e : Governance.Env} {b : ReleaseRoute.Slots}

open BankReleaseTable
variable {a : Accounts}

open BankReleaseAdmission

def Authorized (e : Governance.Env) (a : Accounts) :=
  Venue.Release.authorized e a.owner a.domain a.margin a.pos a.risk a.exec a.ledger = true

def Index (a : Accounts) :=
  byte a.exec 74 = 0 ∧ field a.exec 75 4 = field a.pos 53 4 ∧
    Wire.read a.exec.data 79 2 < Wire.read a.risk.data 54 2

theorem spec : Eligible e a ↔ Authorized e a ∧ Index a := by
  simp only [Eligible,BankReleaseMargin.Active,BankReleaseMargin.seeds,BankReleasePosition.Active,
    BankReleasePosition.seeds,BankReleaseRisk.rule,BankReleaseExec.rule,BankReleaseExec.seeds,
    BankReleaseLinks.Linked,BankReleaseLedger.Valid,BankReleaseLedger.seeds,
    Authorized,Index,Venue.Release.authorized,Registry.user,Bool.and_eq_true,beq_iff_eq,
    decide_eq_true_eq,and_assoc]
  constructor
  · rintro ⟨sig,d,m,w,o,opened,cap,k,mode,idle,ip,parent,enabled,write,risk,domain,id,rec,
      active,pos,root,kind,market,shard,l,cash,base,zero⟩
    exact ⟨sig,d,m,opened,mode,cap,w,o,k,idle,ip,parent,enabled,write,risk,id,domain,rec,
      active,pos,root,l,cash,base,zero,kind,market,shard⟩
  · rintro ⟨sig,d,m,opened,mode,cap,w,o,k,idle,ip,parent,enabled,write,risk,id,domain,rec,
      active,pos,root,l,cash,base,zero,kind,market,shard⟩
    exact ⟨sig,d,m,w,o,opened,cap,k,mode,idle,ip,parent,enabled,write,risk,domain,id,rec,
      active,pos,root,kind,market,shard,l,cash,base,zero⟩

end Program.BankReleaseAuthority
