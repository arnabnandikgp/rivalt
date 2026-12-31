import PlacementLayout
import StartLate

namespace Program.PlacementMargin
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
variable {s t : SvmState} {d p m r pid : Ptr} {e : Env} {dom a terms : Raw}

def seeds (a : Raw) : List Bytes := [Creation.seed "margin",field a 42 32,field a 74 4]

def first (p pid : Ptr) : SolanaM Unit := do
  FirmPublish.header p pid 1698 0x30a1c450c38e1198
  requireWritable p

def last (d p : Ptr) : SolanaM Unit := do
  let v := dataPtr p
  requireKeyEq (v+10) (keyPtr d) 2001
  OrderStart.current v
  SolanaM.require ((← loadU16 v 80) == 0 && (← loadU8 v 78) <= 1) 6005

def check (d p pid : Ptr) : SolanaM Unit := do
  first p pid
  OrderStart.marginKey p pid
  last d p

def Fields (dom a : Raw) :=
  key a 10 = dom.account.key ∧ StartRule.live a ∧ Wire.read a.data 80 2 = 0 ∧ byte a 78 ≤ 1

def Rule (e : Env) (dom a : Raw) :=
  (FirmPermitHeader.Valid a e.runtime.clearing 1698 0x30a1c450c38e1198 ∧ a.account.writable = true) ∧
  e.derive (seeds a) = some (a.account.key,byte a 9) ∧ Fields dom a

structure Input (s : SvmState) (d p pid : Ptr) (e : Env) (dom a : Raw) : Prop where
  domainKey : Address.Stored s (keyPtr d) dom.account.key
  image : Image s p a
  program : Address.Stored s pid e.runtime.clearing
  width : a.data.length = 1698
  space : 104 ≤ s.stackSp.toNat
  address : Derives e a (seeds a) (RegisterLookup.userResult s p pid)

theorem header (h : Input s d p pid e dom a) (t : SvmState) :
    first p pid s = .ok () t ↔
      (FirmPermitHeader.Valid a e.runtime.clearing 1698 0x30a1c450c38e1198 ∧
        a.account.writable = true) ∧ t = s := by
  have n := h.width
  have view : MakerHeader.Image s p a :=
    ⟨h.image.info,h.image.above,h.image.bytes,by omega⟩
  have head := FirmPermitHeader.header (size:=1698) (disc:=0x30a1c450c38e1198)
    view h.program (by decide)
  have w : (¬s.mem (p+ABI.accIsWritableOffset) = 0) ↔ a.account.writable = true := h.image.writable
  simp [first,bind_ok_iff,head,requireWritable_ok_iff,w,and_assoc]

theorem fields (addr : Address.Stored s (keyPtr d) dom.account.key)
    (im : Image s p a) (width : a.data.length = 1698) (t : SvmState) :
    last d p s = .ok () t ↔ Fields dom a ∧ t = s := by
  have eq : readPubkey s (dataPtr p+10) = readPubkey s (keyPtr d) ↔ key a 10 = dom.account.key :=
    GovernInput.linked im addr 10 (by omega)
  have shard : s.readU16 (dataPtr p+80) = 0 ↔ Wire.read a.data 80 2 = 0 := by
    have w : (s.readU16 (dataPtr p+80)).toNat = Wire.read a.data 80 2 :=
      OwnerRead.read16 im.bytes 80 (by omega)
    rw [← UInt16.toNat_inj,w];rfl
  have mode : s.mem (dataPtr p+78) = byte a 78 := AccountImage.asByte im.bytes 78 (by omega)
  have live (u : SvmState) : OrderStart.current (dataPtr p) s = .ok () u ↔ StartRule.live a ∧ u = s :=
    StartLate.current (b:=⟨a,0⟩) im.bytes (by change 83 ≤ a.data.length;omega)
  simp [last,Fields,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,eq,live,
    loadU16,rawLoadU16,loadU8,rawLoadU8,require_ok_iff,shard,mode,and_assoc]

theorem checked (h : Input s d p pid e dom a) :
    Spec s (check d p pid s) 104 (Rule e dom a) := by
  have lookup := GovernCheck.change (StartSeeds.recordAddress (pid:=pid)
    h.image.info.address h.space) h.address.symm
  exact before (header h) (combine lookup (fun _ _ fr =>
    asSpec (fields (dom:=dom) (keyAfter h.domainKey fr) (after h.image fr) h.width)))

end Program.PlacementMargin
