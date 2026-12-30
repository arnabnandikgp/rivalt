import BankReleaseLedger

namespace Program.BankReleaseLinks
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck
variable {e : Governance.Env} {o d m ip a rr l : Raw} {own dom ma pos lay rec lg pid : Ptr}

open BankReleaseRecords BankReleaseScratch

def Linked (d ip a rr : Raw) :=
  key rr 10 = ip.account.key ∧ key rr 42 = d.account.key ∧ byte rr 74 = 0 ∧
  field rr 75 4 = field ip 53 4 ∧ Wire.read rr.data 79 2 < Wire.read a.data 54 2

theorem market (rc : Image s rec rr) (po : Image s pos ip)
    (rs : rr.data.length = 124) (ps : ip.data.length = 157) :
    s.readU32 (AccountView.dataPtr rec+75) = s.readU32 (AccountView.dataPtr pos+53) ↔
      field rr 75 4 = field ip 53 4 := by
  have r : (s.readU32 (AccountView.dataPtr rec+75)).toNat = Wire.read rr.data 75 4 :=
    read32 rc.bytes 75 (by omega)
  have j : (s.readU32 (AccountView.dataPtr pos+53)).toNat = Wire.read ip.data 53 4 :=
    read32 po.bytes 53 (by omega)
  rw [← UInt32.toNat_inj,r,j]
  change decode (field rr 75 4) = decode (field ip 53 4) ↔ _
  have x := (Output.recover (field rr 75 4)).2
  have y := (Output.recover (field ip 53 4)).2
  rw [show (field rr 75 4).length = 4 by simp [field,rs]] at x
  rw [show (field ip 53 4).length = 4 by simp [field,ps]] at y
  exact ⟨fun h => x.symm.trans ((congrArg (encode 4) h).trans y),congrArg decode⟩

theorem checked (rc : Image s rec rr) (po : Image s pos ip) (la : Image s lay a)
    (domain : Address.Stored s (AccountView.keyPtr dom) d.account.key)
    (rs : rr.data.length = 124) (ps : ip.data.length = 157) (ls : a.data.length = 64) :
    links pos lay rec dom s = .ok () t ↔ Linked d ip a rr ∧ t = s := by
  have parent : readPubkey s (AccountView.dataPtr rec+10) = readPubkey s (AccountView.keyPtr pos) ↔
      key rr 10 = ip.account.key := linked rc po.info.address 10 (by omega)
  have root : readPubkey s (AccountView.dataPtr rec+42) = readPubkey s (AccountView.keyPtr dom) ↔
      key rr 42 = d.account.key := linked rc domain 42 (by omega)
  have tag : s.mem (AccountView.dataPtr rec+74) = byte rr 74 := AccountImage.asByte rc.bytes 74 (by omega)
  have bound : s.readU16 (AccountView.dataPtr rec+79) < s.readU16 (AccountView.dataPtr lay+54) ↔
      Wire.read rr.data 79 2 < Wire.read a.data 54 2 := by
    rw [UInt16.lt_iff_toNat_lt,← OwnerRead.read16 rc.bytes 79 (by omega),
      ← OwnerRead.read16 la.bytes 54 (by omega)]
    rfl
  simp [links,Linked,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,
    parent,root,tag,bound,market rc po rs ps,and_assoc]

end Program.BankReleaseLinks
