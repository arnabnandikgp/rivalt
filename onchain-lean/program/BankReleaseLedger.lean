import BankReleasePosition

namespace Program.BankReleaseLedger
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck
variable {e : Governance.Env} {o d m ip a rr l : Raw} {own dom ma pos lay rec lg pid : Ptr}

def seeds (d : Raw) := [Creation.seed "cash",field d 10 2,Creation.zeros 2]

def Valid (e : Governance.Env) (d l : Raw) :=
  Governance.record e l (seeds d) 76 [127,58,92,88,165,5,130,155] ∧
    l.account.writable ∧ key l 10 = d.account.key ∧ Wire.read l.data 42 2 = 0

theorem checked (im : Image s lg l) (sz : l.data.length = 76)
    (domain : Address.Stored s (AccountView.keyPtr dom) d.account.key)
    (prog : Address.Stored s pid e.runtime.clearing) (room : 104 ≤ s.stackSp.toNat)
    (addr : Wire.read l.data 42 2 = 0 →
      Derives e l (seeds d) (CashLedgerGate.answer s lg dom pid)) :
    Spec s (Cash.ledgerRecord lg dom pid s) 104 (Valid e d l) := by
  have recCheck (u : SvmState) := GovernInput.record (e := e) (t := u)
    im prog 76 0x9b8205a5585c3a7f sz (by omega)
  have writable : (¬s.mem (lg+ABI.accIsWritableOffset) = 0) ↔ l.account.writable = true := im.writable
  have eq : readPubkey s (AccountView.dataPtr lg+10) = readPubkey s (AccountView.keyPtr dom) ↔
      key l 10 = d.account.key := linked im domain 10 (by omega)
  have shard : s.readU16 (AccountView.dataPtr lg+42) = 0 ↔ Wire.read l.data 42 2 = 0 := by
    rw [← UInt16.toNat_inj,UInt16.toNat_zero]
    exact iff_of_eq (congrArg (· = 0) (OwnerRead.read16 im.bytes 42 (by omega)))
  have first (t : SvmState) : CashLedgerGate.inspect lg dom pid s = .ok () t ↔
      (Header e l 76 0x9b8205a5585c3a7f ∧ l.account.writable = true ∧
      key l 10 = d.account.key ∧ Wire.read l.data 42 2 = 0) ∧ t = s := by
    simp [CashLedgerGate.inspect,Owner.check,bind_ok_iff,OwnerContext.one,recCheck,requireWritable_ok_iff,
      requireKeyEq_ok_iff,require_ok_iff,writable,eq,and_assoc]
    grind
  have parts : Cash.ledgerRecord lg dom pid = (do
      CashLedgerGate.inspect lg dom pid
      CashLedgerGate.verify lg dom pid) := by
    simp only [CashLedgerGate.inspect,CashLedgerGate.verify,GovernRole.assoc]
    rfl
  rw [parts]
  apply GovernCheck.change (before first (CashLedgerGate.addressStep im room))
  rw [Valid,GovernContract.record_iff,GovernContract.Record]
  constructor
  · rintro ⟨⟨⟨pr,b,len,tag,v⟩,wr,k,z⟩,a⟩
    exact ⟨⟨pr,b,len,tag,v,(addr z).mpr a⟩,wr,k,z⟩
  · rintro ⟨⟨pr,b,len,tag,v,a⟩,wr,k,z⟩
    exact ⟨⟨⟨pr,b,len,tag,v⟩,wr,k,z⟩,(addr z).mp a⟩

end Program.BankReleaseLedger
