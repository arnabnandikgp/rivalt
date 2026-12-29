import BankReleaseFront

namespace Program.BankReleaseMargin
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck
variable {e : Governance.Env} {o d m ip a rr l : Raw} {own dom ma pos lay rec lg pid : Ptr}

def seeds (m : Raw) := [Creation.seed "margin",field m 42 32,field m 74 4]

def Active (e : Governance.Env) (o m : Raw) :=
  Governance.record e m (seeds m) 1698 [152,17,142,195,80,196,161,48] ∧
  m.account.writable ∧ key m 42 = o.account.key ∧ byte m 82 = 0 ∧ Wire.read m.data 150 4 ≤ 16

theorem live (im : Image s ma m) (sz : m.data.length = 1698) :
    OwnerEntry.Live s (AccountView.dataPtr ma) ↔
      byte m 8 = 7 ∧ byte m 82 = 0 ∧ Wire.read m.data 150 4 ≤ 16 := by
  have a : s.readU8 (AccountView.dataPtr ma+8) = byte m 8 := AccountImage.asByte im.bytes 8 (by omega)
  have b : s.readU8 (AccountView.dataPtr ma+82) = byte m 82 := AccountImage.asByte im.bytes 82 (by omega)
  rw [OwnerEntry.Live,a,b,UInt32.le_iff_toNat_le]
  have n : (s.readU32 (AccountView.dataPtr ma+150)).toNat = Wire.read m.data 150 4 :=
    read32 im.bytes 150 (by omega)
  rw [n];rfl

theorem header (im : Image s ma m) (sz : m.data.length = 1698)
    (prog : Address.Stored s pid e.runtime.clearing)
    (who : Address.Stored s (AccountView.keyPtr own) o.account.key) :
    OwnerEntry.Authorized s own ma pid ↔
      m.account.writable ∧ m.account.program = e.runtime.clearing ∧
      m.data.take 8 = [152,17,142,195,80,196,161,48] ∧ key m 42 = o.account.key := by
  have link : readPubkey s (AccountView.dataPtr ma+42) = readPubkey s (AccountView.keyPtr own) ↔
      key m 42 = o.account.key := linked im who 42 (by omega)
  simp only [OwnerEntry.Authorized,im.info.marker,im.writable,
    AccountImage.keyEq im.info.program.bytes.data prog.bytes.data,
    OwnerAdmission.readLength im.info 1698 sz,AccountImage.tagEq im.bytes (by omega) 0x30a1c450c38e1198,
    link,true_and]
  rfl

theorem checked (im : Image s ma m) (sz : m.data.length = 1698)
    (prog : Address.Stored s pid e.runtime.clearing)
    (who : Address.Stored s (AccountView.keyPtr own) o.account.key)
    (space : 104 ≤ s.stackSp.toNat)
    (answer : key m 42 = o.account.key → Derives e m (seeds m) (Address.margin s own ma pid)) :
    Spec s (Owner.requireMargin own ma pid 6006 s) 104 (Active e o m) := by
  refine ⟨?_,fun _ ok => (BankCashCheck.margin space ok).2⟩
  rw [Active,GovernContract.record_iff,GovernContract.Record]
  have head := header im sz prog who
  have addr := Address.marginCheck s own ma pid _ im.info.address space
  constructor
  · rintro ⟨t,ok⟩
    obtain ⟨auth,check,last⟩ := (OwnerEntry.marginCheck ..).mp ok
    obtain ⟨wr,pr,tag,owner⟩ := head.mp auth
    obtain ⟨version,clear,cap⟩ := (live (after im (BankCashCheck.marginScratch space check)) sz).mp last
    exact ⟨⟨pr,im.dataAccount,sz,tag,version,(answer owner).mpr (addr.mp ⟨_,check⟩)⟩,wr,owner,clear,cap⟩
  · rintro ⟨⟨pr,_,_,tag,version,der⟩,wr,owner,clear,cap⟩
    obtain ⟨t,check⟩ := addr.mpr ((answer owner).mp der)
    exact ⟨t,(OwnerEntry.marginCheck ..).mpr ⟨head.mpr ⟨wr,pr,tag,owner⟩,check,
      (live (after im (BankCashCheck.marginScratch space check)) sz).mpr ⟨version,clear,cap⟩⟩⟩

end Program.BankReleaseMargin
