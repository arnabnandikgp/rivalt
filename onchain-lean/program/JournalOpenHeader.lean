import JournalOpenPlan

namespace Program.JournalOpenHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr)
open OwnerPair (program)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}
open JournalOpenRule
variable {f : Fixed}

structure Slots where
  g : Ptr
  c : Ptr
  d : Ptr
  m : Ptr
  i : Ptr
  y : Ptr
  z : Ptr
  pid : Ptr
  ix : Ptr

def slots (p len : Ptr) (xs : List SerializedAccSpec) : Slots :=
  ⟨accPtr p xs 0,accPtr p xs 1,accPtr p xs 2,accPtr p xs 3,accPtr p xs 4,
   accPtr p xs 5,accPtr p xs 6,program p xs len,OwnerPair.message p xs⟩

def check (q : Slots) := JournalOpen.headers q.g q.c q.d q.m q.i q.y q.z q.pid

theorem marker (op : JournalOpen.record p pid size tag s = .ok () t) :
    s.mem p = ABI.nonDupMarker ∧ t = s := by
  simp [JournalOpen.record,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireKeyEq_ok_iff,AccountView.dataLen,loadU64,rawLoadU64,rawLoadU8,Owner.check,
    require_ok_iff,and_assoc] at op
  grind

theorem valid {a : Raw} {k : Key} (im : MakerHeader.Image s p a)
    (id : Address.Stored s pid k) (min : 8 ≤ size.toNat) (t : SvmState) :
    JournalOpen.record p pid size tag s = .ok () t ↔ MakerHeader.Valid a k size tag ∧ t = s := by
  rw [← MakerHeader.record im id min t]
  have width (n : Ptr) (large : size ≤ n) : 8 ≤ n :=
    UInt64.le_iff_toNat_le.mpr (Nat.le_trans min (UInt64.le_iff_toNat_le.mp large))
  simp [JournalOpen.record,MakerPublish.record,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireKeyEq_ok_iff,AccountView.dataLen,loadU64,rawLoadU64,rawLoadU8,Owner.check,
    require_ok_iff,and_assoc]
  grind

def system (p : Ptr) : SolanaM Unit := do
  SolanaM.require (!(← Create.nonzero (keyPtr p))) 2007

theorem systemIff : system p s = .ok () t ↔ CPI.checkSystemProg p s = .ok () t := by
  simp [system,Create.nonzero,CPI.checkSystemProg,bind_ok_iff,require_ok_iff,
    loadU64,rawLoadU64,and_assoc]

variable {q : Slots}

theorem markers (op : check q s = .ok () t) :
    s.mem q.c = ABI.nonDupMarker ∧ s.mem q.d = ABI.nonDupMarker ∧
    s.mem q.m = ABI.nonDupMarker ∧ s.mem q.i = ABI.nonDupMarker ∧
    s.mem q.y = ABI.nonDupMarker ∧ s.mem q.z = ABI.nonDupMarker ∧ t = s := by
  simp only [check,JournalOpen.headers,bind_ok_iff,OwnerContext.one,
    requireSigner_ok_iff,requireWritable_ok_iff,requireNonDup_ok_iff,rawLoadU8,
    AccountView.isExecutable,Create.nonzero,loadU64_ok_iff,pure_ok_iff,require_ok_iff,SvmStep.ok.injEq] at op
  obtain ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,a,_,b,_,c,_,d,rest⟩ := op
  obtain ⟨cfg,rfl⟩ := marker a
  obtain ⟨dom,rfl⟩ := marker b
  obtain ⟨mkt,rfl⟩ := marker c
  obtain ⟨ins,rfl⟩ := marker d
  grind

structure Images (s : SvmState) (q : Slots) (rt : Runtime) (f : Fixed) : Prop where
  payer : BankSlot.Slot s q.g f.gov.raw f.gov.funds
  cfg : MakerHeader.Image s q.c f.cfg.raw
  dom : MakerHeader.Image s q.d f.dom.raw
  market : MakerHeader.Image s q.m f.market.raw
  insurance : MakerHeader.Image s q.i f.insurance.raw
  journal : BankSlot.Slot s q.y f.journal.raw f.journal.funds
  system : BankSlot.Slot s q.z f.sys.raw f.sys.funds
  id : Address.Stored s q.pid rt.env.program
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  size : f.journal.raw.data.length < 2^64

variable (h : Images s q rt f)
include h

theorem linked : CreateFresh.Linked s q.g q.y q.z f.gov.raw f.journal.raw f.sys.raw f.journal.funds :=
  ⟨h.payer.info,h.journal.info,h.system.info,h.payer.signer,h.payer.writable,h.journal.writable,
    h.system.executable,h.journal.executable,h.journal.balance,h.size⟩

theorem checked : check q s = .ok () t ↔ header rt f ∧ t = s := by
  let verified : SolanaM Unit := do
    system q.z
    SolanaM.require (← AccountView.isExecutable q.z) 2007
  have sys (v : SvmState) : verified s = .ok () v ↔
      (f.sys.raw.account.key = 0 ∧ f.sys.raw.executable = true) ∧ v = s := by
    simp [verified,bind_ok_iff,OwnerContext.one,systemIff,
      CreateFresh.system h.system.info.address.bytes.data,AccountView.isExecutable,
      require_ok_iff,and_assoc]
    have flag : s.mem (q.z+3) ≠ 0 ↔ f.sys.raw.executable = true := h.system.executable
    grind
  have parts : check q = (do
      requireSigner q.g
      requireWritable q.g Err.missingRequiredSignature
      JournalOpen.record q.c q.pid 42 0x288348732b65272d
      JournalOpen.record q.d q.pid 82 0x1b7329923fe7bfa7
      JournalOpen.record q.m q.pid 83 0x9ac6e30037d5bedb
      JournalOpen.record q.i q.pid 92 0xe1970b03a7939a88
      requireNonDup q.y 2040
      let marker ← rawLoadU8 q.z
      requireNonDup q.z (if marker == 0 || marker == 5 then 2040 else 2007)
      verified : SolanaM Unit) := by
    simp only [verified,system,GovernRole.assoc]
    rfl
  rw [parts]
  simp only [bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,requireWritable_ok_iff,
    requireNonDup_ok_iff,rawLoadU8,SvmStep.ok.injEq]
  constructor
  · rintro ⟨_,⟨sg,rfl⟩,_,⟨wr,rfl⟩,_,a,_,b,_,c,_,d,_,⟨_,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,last⟩
    obtain ⟨cfg,rfl⟩ := (valid h.cfg h.id (by decide) _).mp a
    obtain ⟨dom,rfl⟩ := (valid h.dom h.id (by decide) _).mp b
    obtain ⟨mkt,rfl⟩ := (valid h.market h.id (by decide) _).mp c
    obtain ⟨ins,rfl⟩ := (valid h.insurance h.id (by decide) _).mp d
    obtain ⟨key,rfl⟩ := (sys _).mp last
    exact ⟨⟨h.payer.signer.mp sg,h.payer.writable.mp wr,cfg,dom,mkt,ins,key⟩,rfl⟩
  · rintro ⟨⟨sg,wr,cfg,dom,mkt,ins,key⟩,rfl⟩
    exact ⟨_,⟨h.payer.signer.mpr sg,rfl⟩,_,⟨h.payer.writable.mpr wr,rfl⟩,
      _,(valid h.cfg h.id (by decide) _).mpr ⟨cfg,rfl⟩,
      _,(valid h.dom h.id (by decide) _).mpr ⟨dom,rfl⟩,
      _,(valid h.market h.id (by decide) _).mpr ⟨mkt,rfl⟩,
      _,(valid h.insurance h.id (by decide) _).mpr ⟨ins,rfl⟩,
      _,⟨h.journal.info.marker,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨h.system.info.marker,rfl⟩,
      (sys _).mpr ⟨key,rfl⟩⟩

end Program.JournalOpenHeader
