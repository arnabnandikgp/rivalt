import BankReleaseMargin

namespace Program.BankReleasePosition
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck
variable {e : Governance.Env} {o d m ip a rr l : Raw} {own dom ma pos lay rec lg pid : Ptr}

def seeds (m ip : Raw) := [Creation.seed "iso",asBytes m.account.key,field ip 53 4,field ip 42 2]

def Active (e : Governance.Env) (m ip : Raw) :=
  byte m 78 = 0 ∧ byte m 79 = 0 ∧
  Governance.record e ip (seeds m ip) 157 [103,169,71,192,114,182,83,62] ∧
  key ip 10 = m.account.key ∧ byte ip 44 = 0 ∧ ip.account.writable

theorem kind (im : Image s ma m) (sz : m.data.length = 1698) :
    OwnerPosition.kind ma s = .ok () t ↔ (byte m 78 = 0 ∧ byte m 79 = 0) ∧ t = s := by
  have a : s.mem (AccountView.dataPtr ma+78) = byte m 78 := AccountImage.asByte im.bytes 78 (by omega)
  have b : s.mem (AccountView.dataPtr ma+79) = byte m 79 := AccountImage.asByte im.bytes 79 (by omega)
  simp [OwnerPosition.kind,bind_ok_iff,require_ok_iff,a,b,and_assoc]

theorem live (im : Image s pos ip) (sz : ip.data.length = 157) :
    OwnerPosition.live (AccountView.dataPtr pos) s = .ok () t ↔
      (byte ip 8 = 7 ∧ byte ip 44 = 0) ∧ t = s := by
  have a : s.mem (AccountView.dataPtr pos+8) = byte ip 8 := AccountImage.asByte im.bytes 8 (by omega)
  have b : s.mem (AccountView.dataPtr pos+44) = byte ip 44 := AccountImage.asByte im.bytes 44 (by omega)
  simp [OwnerPosition.live,bind_ok_iff,require_ok_iff,a,b,and_assoc]

theorem header (im : Image s pos ip) (sz : ip.data.length = 157)
    (prog : Address.Stored s pid e.runtime.clearing)
    (parent : Address.Stored s (AccountView.keyPtr ma) m.account.key) :
    OwnerPosition.Authorized s ma pos pid ↔
      ip.account.writable ∧ ip.account.program = e.runtime.clearing ∧
      ip.data.take 8 = [103,169,71,192,114,182,83,62] ∧ key ip 10 = m.account.key := by
  have link : readPubkey s (AccountView.dataPtr pos+10) = readPubkey s (AccountView.keyPtr ma) ↔
      key ip 10 = m.account.key := linked im parent 10 (by omega)
  simp only [OwnerPosition.Authorized,im.info.marker,im.writable,
    AccountImage.keyEq im.info.program.bytes.data prog.bytes.data,
    OwnerAdmission.readLength im.info 157 sz,AccountImage.tagEq im.bytes (by omega) 0x3e53b672c047a967,
    link,true_and]
  rfl

theorem checked (im : Image s pos ip) (sz : ip.data.length = 157)
    (parent : Image s ma m) (ms : m.data.length = 1698)
    (prog : Address.Stored s pid e.runtime.clearing)
    (space : 120 ≤ s.stackSp.toNat)
    (answer : Derives e ip (seeds m ip) (OwnerPosition.key s ma pos pid)) :
    Spec s (Owner.requirePosition ma pos pid s) 120 (Active e m ip) := by
  refine ⟨?_,fun _ ok => (BankReleaseScratch.position space ok).2⟩
  have head := header im sz prog parent.info.address
  have addr := OwnerPosition.checked s ma pos pid _ im.info.address space
  have last (u : SvmState) (step : OwnerPosition.address ma pos pid s = .ok () u) :
      Image u pos ip := by
    obtain ⟨f,q⟩ := OwnerPosition.kept space step
    have fr : Frame s u 120 := ⟨by
      rw [f.sp,u64_sub_toNat_noWrap (by exact space),show (120:Ptr).toNat = 120 by rfl]
      omega,f.keep,q⟩
    exact after im fr
  simp only [GovernProof.Success,OwnerPosition.parts,bind_ok_iff,OwnerContext.one,kind parent ms,
    OwnerPosition.headerCheck,Active,GovernContract.record_iff,GovernContract.Record]
  constructor
  · rintro ⟨_,_,⟨⟨mode,state⟩,rfl⟩,_,⟨auth,rfl⟩,_,check,done⟩
    obtain ⟨wr,pr,tag,parent⟩ := head.mp auth
    obtain ⟨⟨version,enabled⟩,_⟩ := (live (last _ check) sz).mp done
    exact ⟨mode,state,⟨pr,im.dataAccount,sz,tag,version,answer.mpr (addr.mp ⟨_,check⟩)⟩,parent,enabled,wr⟩
  · rintro ⟨mode,state,⟨pr,_,_,tag,version,der⟩,parent,enabled,wr⟩
    obtain ⟨t,check⟩ := addr.mpr (answer.mp der)
    exact ⟨t,s,⟨⟨mode,state⟩,rfl⟩,s,⟨head.mpr ⟨wr,pr,tag,parent⟩,rfl⟩,t,check,
      (live (last _ check) sz).mpr ⟨⟨version,enabled⟩,rfl⟩⟩

end Program.BankReleasePosition
