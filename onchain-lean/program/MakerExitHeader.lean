import MakerExitLookup

namespace Program.MakerExitHeader
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u : SvmState} {p o a b pid len count : Ptr}
  {owner reg m : Raw} {e : MakerExitRequest.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open MakerExitLookup
variable {size disc : Ptr} {k : Key}

def Valid (reg : Raw) (k : Key) (size disc : Ptr) :=
  reg.account.writable = true ∧ reg.account.program = k ∧
  reg.data.length = size.toNat ∧ reg.data.take 8 = encode 8 disc.toNat

theorem header (im : MakerHeader.Image s a reg) (id : Address.Stored s pid k)
    (writable : s.readU8 (a+ABI.accIsWritableOffset) ≠ 0 ↔ reg.account.writable = true)
    (min : 8 ≤ size.toNat) (t : SvmState) :
    MakerExit.header a pid size disc s = .ok () t ↔ Valid reg k size disc ∧ t = s := by
  have fit := im.fit
  have len : reg.data.length = (UInt64.ofNat reg.data.length).toNat := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fit]
  have width : UInt64.ofNat reg.data.length = size ↔ reg.data.length = size.toNat := by
    rw [← UInt64.toNat_inj,← len]
  by_cases enough : reg.data.length = size.toNat
  · have eq := AccountImage.tagEq im.bytes (by omega) disc
    simp [MakerExit.header,Owner.check,AccountView.dataLen,bind_ok_iff,requireNonDup_ok_iff,
      requireWritable_ok_iff,requireKeyEq_ok_iff,require_ok_iff,OwnerContext.one,Valid,
      im.info.marker,eq,AccountImage.keyEq im.info.program.bytes.data id.bytes.data,
      OwnerAdmission.readLength im.info _ len,enough,and_assoc]
    exact fun _ _ _ => writable
  · simp [MakerExit.header,Owner.check,AccountView.dataLen,bind_ok_iff,requireNonDup_ok_iff,
      requireWritable_ok_iff,requireKeyEq_ok_iff,require_ok_iff,OwnerContext.one,Valid,
      im.info.marker,OwnerAdmission.readLength im.info _ len,width,enough]

def checkReg (o a b : Ptr) : SolanaM Unit := do
  requireKeyEq (data a+78) (name b) 2001
  requireKeyEq (data a+46) (name o) 2001
  SolanaM.require ((← loadU8 (data a) 8) == 7 && (← loadU8 (data a) 214) == 1) 6014

def checkMargin (o a b : Ptr) : SolanaM Unit := do
  requireKeyEq (data b+42) (name o) 2001
  SolanaM.require ((← loadU8 (data b) 8) == 7 && (← loadU8 (data b) 79) == 1 &&
    (← loadU8 (data b) 82) == 0) 6014
  requireKeyEq (data b+10) (data a+14) 6014
  Owner.check ((← loadU32 (data b) 150) <= 16)

theorem regParts :
    MakerExit.registration o a b pid = (do
      MakerExit.header a pid 215 0x420dd5c7976ac4e7
      regKey a pid
      checkReg o a b : SolanaM Unit) := by
  simp only [regKey,MakerAddress.verify,GovernRole.assoc]
  rfl

theorem marginParts :
    MakerExit.margin o a b pid = (do
      MakerExit.header b pid 1698 0x30a1c450c38e1198
      marginKey o a b pid
      checkMargin o a b : SolanaM Unit) := by
  simp only [marginKey,MakerAddress.verify,GovernRole.assoc]
  rfl

end Program.MakerExitHeader
