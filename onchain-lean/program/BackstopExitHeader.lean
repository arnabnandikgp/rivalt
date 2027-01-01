import BackstopExitRule
import StartInput

namespace Program.BackstopExitHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open BackstopExitRule
variable {f : Fixed}
open OwnerPair (program)

structure Slots where
  o : Ptr
  m : Ptr
  c : Ptr
  pid : Ptr

def slots (p len : Ptr) (xs : List SerializedAccSpec) : Slots :=
  ⟨accPtr p xs 0,accPtr p xs 1,accPtr p xs 2,program p xs len⟩

def check (q : Slots) := BackstopExit.headers q.o q.m q.c q.pid

theorem stable (op : BackstopExit.record p pid size tag s = .ok () t) : t = s := by
  simp [BackstopExit.record,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    AccountView.dataLen,loadU64,rawLoadU64,Owner.check,require_ok_iff,and_assoc] at op
  exact op.2.2.2.2

theorem valid {a : Raw} {k : Key} (im : MakerHeader.Image s p a)
    (id : Address.Stored s pid k) (min : 8 ≤ size.toNat) (t : SvmState) :
    BackstopExit.record p pid size tag s = .ok () t ↔ MakerHeader.Valid a k size tag ∧ t = s := by
  rw [← MakerHeader.record im id min t]
  have width (n : Ptr) (large : size ≤ n) : 8 ≤ n :=
    UInt64.le_iff_toNat_le.mpr (Nat.le_trans min (UInt64.le_iff_toNat_le.mp large))
  simp [BackstopExit.record,MakerPublish.record,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireKeyEq_ok_iff,AccountView.dataLen,loadU64,rawLoadU64,im.info.marker,Owner.check,
    require_ok_iff,and_assoc]
  grind



variable {q : Slots}

theorem markers (op : check q s = .ok () t) :
    s.mem q.m = ABI.nonDupMarker ∧ s.mem q.c = ABI.nonDupMarker ∧ t = s := by
  simp only [check,BackstopExit.headers,bind_ok_iff,OwnerContext.one,
    requireSigner_ok_iff,requireNonDup_ok_iff,requireWritable_ok_iff,loadU32_ok_iff,
    AccountView.dataLen,rawLoadU64,SvmStep.ok.injEq,Owner.check,require_ok_iff] at op
  obtain ⟨_,⟨_,rfl⟩,_,⟨a,rfl⟩,_,im,rest⟩ := op
  obtain rfl := stable im
  obtain ⟨_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,_,⟨b,rfl⟩,_,ic,_,rfl⟩ := rest
  exact ⟨a,b,stable ic⟩

structure Images (s : SvmState) (q : Slots) (rt : Runtime) (f : Fixed) : Prop where
  owner : BankSlot.Slot s q.o f.owner.raw f.owner.funds
  margin : MakerHeader.Image s q.m f.margin.raw
  capacity : MakerHeader.Image s q.c f.capacity.raw
  writable : s.mem (q.c+2) ≠ 0 ↔ f.capacity.raw.account.writable = true
  id : Address.Stored s q.pid rt.env.program
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat

variable (h : Images s q rt f)
include h

theorem sizeCheck (wide : 162 ≤ f.margin.raw.data.length) :
    s.readU64 (q.m+ABI.accDataLenOffset) ≥
      162 + 96 * (s.readU32 (dataPtr q.m+150)).toUInt64 ↔
      162 + 96 * Wire.read f.margin.raw.data 150 4 ≤ f.margin.raw.data.length := by
  have fit := h.margin.fit
  have n := s.readU32 (dataPtr q.m+150) |>.toNat_lt
  have length : f.margin.raw.data.length = (UInt64.ofNat f.margin.raw.data.length).toNat := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fit]
  rw [OwnerAdmission.readLength h.margin.info _ length,ge_iff_le,UInt64.le_iff_toNat_le,← length,
    ← read32 h.margin.bytes 150 (by omega),UInt64.toNat_add,UInt64.toNat_mul,
    UInt32.toNat_toUInt64,show (162:Ptr).toNat = 162 by rfl,show (96:Ptr).toNat = 96 by rfl]
  rw [Nat.mod_eq_of_lt (show 96 * _ < 2^64 by omega),Nat.mod_eq_of_lt (by omega)]
  rfl

theorem checked : check q s = .ok () t ↔ header rt f ∧ t = s := by
  have m := valid (tag:=0x30a1c450c38e1198) (size:=162) h.margin h.id (by decide)
  have c := valid (tag:=0x12de1c2710f6f5cd) (size:=127) h.capacity h.id (by decide)
  simp only [check,BackstopExit.headers,bind_ok_iff,OwnerContext.one,
    requireSigner_ok_iff,requireNonDup_ok_iff,requireWritable_ok_iff,loadU32_ok_iff,
    AccountView.dataLen,rawLoadU64,SvmStep.ok.injEq,Owner.check,require_ok_iff,decide_eq_true_eq]
  constructor
  · rintro ⟨_,⟨sg,rfl⟩,_,⟨_,rfl⟩,_,im,rest⟩
    obtain ⟨hm,rfl⟩ := (m _).mp im
    obtain ⟨_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨le,rfl⟩,_,⟨_,rfl⟩,_,ic,wr,rfl⟩ := rest
    obtain ⟨hc,rfl⟩ := (c _).mp ic
    exact ⟨⟨h.owner.signer.mp sg,hm,(sizeCheck h hm.2.1).mp le,hc,h.writable.mp wr⟩,rfl⟩
  · rintro ⟨⟨sg,hm,le,hc,wr⟩,rfl⟩
    exact ⟨_,⟨h.owner.signer.mpr sg,rfl⟩,_,⟨h.margin.info.marker,rfl⟩,
      _,(m _).mpr ⟨hm,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,⟨(sizeCheck h hm.2.1).mpr le,rfl⟩,_,⟨h.capacity.info.marker,rfl⟩,
      _,(c _).mpr ⟨hc,rfl⟩,h.writable.mpr wr,rfl⟩

end Program.BackstopExitHeader
