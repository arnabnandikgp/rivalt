import BackstopRegisterWire
import BackstopExitHeader
import BudgetOpenHeader

namespace Program.BackstopRegisterHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopRegisterRule
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {f : Fixed} {k : Bumps}
open BackstopRegisterWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open BackstopExitHeader (stable valid)
open BackstopRegisterWire (check)

structure Images (s : SvmState) (q : Slots) (rt : Runtime) (f : Fixed) : Prop where
  g : BankSlot.Slot s q.g f.g.raw f.g.funds
  o : BankSlot.Slot s q.o f.o.raw f.o.funds
  cfg : MakerHeader.Image s q.c f.cfg.raw
  dom : MakerHeader.Image s q.d f.dom.raw
  m : MakerHeader.Image s q.m f.m.raw
  b : MakerHeader.Image s q.b f.b.raw
  src : MakerHeader.Image s q.src f.src.raw
  capWrite : s.mem (q.b+2) ≠ 0 ↔ f.b.raw.account.writable = true
  srcWrite : s.mem (q.src+2) ≠ 0 ↔ f.src.raw.account.writable = true
  root : BankSlot.Slot s q.root f.root.raw f.root.funds
  pos : BankSlot.Slot s q.pos f.pos.raw f.pos.funds
  cap : BankSlot.Slot s q.cap f.cap.raw f.cap.funds
  sys : BankSlot.Slot s q.sys f.sys.raw f.sys.funds
  id : Address.Stored s q.pid rt.env.program
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat

theorem parent (op : BackstopRegister.parent p pid size tag s = .ok () t) :
    s.mem p = ABI.nonDupMarker ∧ t = s := by
  simp only [BackstopRegister.parent,bind_ok_iff,OwnerContext.one,rawLoadU8,
    SvmStep.ok.injEq,requireNonDup_ok_iff] at op
  obtain ⟨_,_,⟨rfl,rfl⟩,_,⟨m,rfl⟩,h⟩ := op
  exact ⟨m,stable h⟩

theorem validParent {a : Raw} {k : Key} (im : MakerHeader.Image s p a)
    (id : Address.Stored s pid k) (min : 8 ≤ size.toNat) (t : SvmState) :
    BackstopRegister.parent p pid size tag s = .ok () t ↔ MakerHeader.Valid a k size tag ∧ t = s := by
  rw [← valid im id min t]
  simp only [BackstopRegister.parent,bind_ok_iff,OwnerContext.one,rawLoadU8,
    SvmStep.ok.injEq,requireNonDup_ok_iff]
  constructor
  · rintro ⟨_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,hit⟩;exact hit
  · intro hit;exact ⟨_,_,⟨rfl,rfl⟩,_,⟨im.info.marker,rfl⟩,hit⟩

theorem markers (op : check q s = .ok () t) :
    s.mem q.o = ABI.nonDupMarker ∧ s.mem q.c = ABI.nonDupMarker ∧
    s.mem q.d = ABI.nonDupMarker ∧ s.mem q.m = ABI.nonDupMarker ∧
    s.mem q.b = ABI.nonDupMarker ∧ s.mem q.src = ABI.nonDupMarker ∧
    s.mem q.root = ABI.nonDupMarker ∧ s.mem q.pos = ABI.nonDupMarker ∧
    s.mem q.cap = ABI.nonDupMarker ∧ s.mem q.sys = ABI.nonDupMarker := by
  simp only [BackstopRegisterWire.check,BackstopRegister.headers,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨u,h,v,r,y⟩ := op
  simp only [BackstopRegister.signers,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireWritable_ok_iff,requireNonDup_ok_iff] at h
  obtain ⟨_,⟨_,rfl⟩,_,⟨o,rfl⟩,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,ct,_,dt,mt⟩ := h
  obtain ⟨c,rfl⟩ := parent ct
  obtain ⟨d,rfl⟩ := parent dt
  obtain ⟨m,rfl⟩ := parent mt
  simp only [BackstopRegister.records,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,
    requireNonDup_ok_iff,loadU32_ok_iff,AccountView.dataLen,rawLoadU64,SvmStep.ok.injEq,
    Owner.check,require_ok_iff] at r
  obtain ⟨_,⟨b,rfl⟩,_,bt,rest⟩ := r
  obtain rfl := stable bt
  obtain ⟨_,⟨_,rfl⟩,_,⟨src,rfl⟩,_,st,rest⟩ := rest
  obtain rfl := stable st
  obtain ⟨_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,_,rfl⟩ := rest
  simp only [BackstopRegister.targets,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,rawLoadU8,
    SvmStep.ok.injEq] at y
  obtain ⟨_,⟨root,rfl⟩,_,⟨pos,rfl⟩,_,⟨cap,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨sys,rfl⟩,_⟩ := y
  exact ⟨o,c,d,m,b,src,root,pos,cap,sys⟩

variable (h : Images s q rt f)
include h

theorem sizeCheck (wide : 162 ≤ f.src.raw.data.length) :
    s.readU64 (q.src+ABI.accDataLenOffset) ≥
      162 + 96 * (s.readU32 (dataPtr q.src+150)).toUInt64 ↔
      162 + 96 * Wire.read f.src.raw.data 150 4 ≤ f.src.raw.data.length := by
  have fit := h.src.fit
  have n := s.readU32 (dataPtr q.src+150) |>.toNat_lt
  have length : f.src.raw.data.length = (UInt64.ofNat f.src.raw.data.length).toNat := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fit]
  rw [OwnerAdmission.readLength h.src.info _ length,ge_iff_le,UInt64.le_iff_toNat_le,← length,
    ← read32 h.src.bytes 150 (by omega),UInt64.toNat_add,UInt64.toNat_mul,
    UInt32.toNat_toUInt64,show (162:Ptr).toNat = 162 by rfl,show (96:Ptr).toNat = 96 by rfl]
  rw [Nat.mod_eq_of_lt (show 96 * _ < 2^64 by omega),Nat.mod_eq_of_lt (by omega)]
  rfl


theorem signerCheck : BackstopRegister.signers q.g q.o q.c q.d q.m q.pid s = .ok () t ↔
    signers rt f ∧ t = s := by
  have c := validParent (tag:=0x288348732b65272d) (size:=42) h.cfg h.id (by decide)
  have d := validParent (tag:=0x1b7329923fe7bfa7) (size:=82) h.dom h.id (by decide)
  have m := validParent (tag:=0x9ac6e30037d5bedb) (size:=83) h.m h.id (by decide)
  simp only [BackstopRegister.signers,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireWritable_ok_iff,requireNonDup_ok_iff]
  constructor
  · rintro ⟨_,⟨g,rfl⟩,_,⟨_,rfl⟩,_,⟨o,rfl⟩,_,⟨w,rfl⟩,_,ct,_,dt,mt⟩
    obtain ⟨cfg,rfl⟩ := (c _).mp ct
    obtain ⟨dom,rfl⟩ := (d _).mp dt
    obtain ⟨mkt,rfl⟩ := (m _).mp mt
    exact ⟨⟨h.g.signer.mp g,h.o.signer.mp o,h.o.writable.mp w,cfg,dom,mkt⟩,rfl⟩
  · rintro ⟨⟨g,o,w,cfg,dom,mkt⟩,rfl⟩
    exact ⟨_,⟨h.g.signer.mpr g,rfl⟩,_,⟨h.o.info.marker,rfl⟩,_,⟨h.o.signer.mpr o,rfl⟩,
      _,⟨h.o.writable.mpr w,rfl⟩,_,(c _).mpr ⟨cfg,rfl⟩,_,(d _).mpr ⟨dom,rfl⟩,(m _).mpr ⟨mkt,rfl⟩⟩

theorem recordCheck : BackstopRegister.records q.b q.src q.pid s = .ok () t ↔
    records rt f ∧ t = s := by
  have b := valid (tag:=0x462906f4ce9d4e28) (size:=76) h.b h.id (by decide)
  have a := valid (tag:=0x30a1c450c38e1198) (size:=162) h.src h.id (by decide)
  simp only [BackstopRegister.records,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,
    requireNonDup_ok_iff,loadU32_ok_iff,AccountView.dataLen,rawLoadU64,SvmStep.ok.injEq,
    Owner.check,require_ok_iff,decide_eq_true_eq]
  constructor
  · rintro ⟨_,⟨_,rfl⟩,_,bt,rest⟩
    obtain ⟨cap,rfl⟩ := (b _).mp bt
    obtain ⟨_,⟨bc,rfl⟩,_,⟨_,rfl⟩,_,st,rest⟩ := rest
    obtain ⟨src,rfl⟩ := (a _).mp st
    obtain ⟨_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨le,rfl⟩,wr,rfl⟩ := rest
    exact ⟨⟨cap,h.capWrite.mp bc,src,(sizeCheck h src.2.1).mp le,h.srcWrite.mp wr⟩,rfl⟩
  · rintro ⟨⟨cap,bc,src,le,wr⟩,rfl⟩
    exact ⟨_,⟨h.b.info.marker,rfl⟩,_,(b _).mpr ⟨cap,rfl⟩,_,⟨h.capWrite.mpr bc,rfl⟩,
      _,⟨h.src.info.marker,rfl⟩,_,(a _).mpr ⟨src,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,⟨(sizeCheck h src.2.1).mpr le,rfl⟩,h.srcWrite.mpr wr,rfl⟩

open BudgetOpenHeader (systemCheck system systemIff)
theorem targetCheck : BackstopRegister.targets q.root q.pos q.cap q.sys s = .ok () t ↔
    (f.sys.raw.account.key = 0 ∧ f.sys.raw.executable = true) ∧ t = s := by
  have sys (v : SvmState) : systemCheck q.sys s = .ok () v ↔
      (f.sys.raw.account.key = 0 ∧ f.sys.raw.executable = true) ∧ v = s := by
    have test (u : SvmState) : system q.sys s = .ok () u ↔ f.sys.raw.account.key = 0 ∧ u = s :=
      systemIff.trans (CreateFresh.system h.sys.info.address.bytes.data)
    simp only [systemCheck,bind_ok_iff,OwnerContext.one,test,AccountView.isExecutable,Owner.check,
      rawLoadU8,pure_ok_iff,require_ok_iff,SvmStep.ok.injEq]
    have exe := h.sys.executable
    grind

  have parts : BackstopRegister.targets q.root q.pos q.cap q.sys = (do
      requireNonDup q.root 2040
      requireNonDup q.pos 2040
      requireNonDup q.cap 2040
      let k ← rawLoadU8 q.sys
      requireNonDup q.sys (if k == 1 || (k >= 5 && k <= 9) then 2040 else 2007)
      systemCheck q.sys : SolanaM Unit) := rfl
  rw [parts]
  simp only [bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,rawLoadU8,SvmStep.ok.injEq]
  constructor
  · rintro ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,ok⟩
    exact (sys _).mp ok
  · intro ok
    exact ⟨_,⟨h.root.info.marker,rfl⟩,_,⟨h.pos.info.marker,rfl⟩,_,⟨h.cap.info.marker,rfl⟩,
      _,_,⟨rfl,rfl⟩,_,⟨h.sys.info.marker,rfl⟩,(sys _).mpr ok⟩

theorem checked : BackstopRegisterWire.check q s = .ok () t ↔ header rt f ∧ t = s := by
  simp only [BackstopRegisterWire.check,BackstopRegister.headers,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,sg,_,rc,tg⟩
    obtain ⟨a,rfl⟩ := (signerCheck h).mp sg
    obtain ⟨b,rfl⟩ := (recordCheck h).mp rc
    obtain ⟨c,rfl⟩ := (targetCheck h).mp tg
    exact ⟨⟨a,b,c⟩,rfl⟩
  · rintro ⟨⟨a,b,c⟩,rfl⟩
    exact ⟨_,(signerCheck h).mpr ⟨a,rfl⟩,_,(recordCheck h).mpr ⟨b,rfl⟩,(targetCheck h).mpr ⟨c,rfl⟩⟩

end Program.BackstopRegisterHeader
