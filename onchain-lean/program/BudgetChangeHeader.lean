import BudgetChangeRule

namespace Program.BudgetChangeHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime distinct)
open AccountView (keyPtr)
open BankWire (message)
open OwnerPair (program)
variable {s t u v w : SvmState} {p len pid ix count : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg data : Bytes} {g c m b : Row} {rows rest out : List Row}
open BudgetChangeRule

open StartInput (Input)

structure Slots where
  g : Ptr
  c : Ptr
  m : Ptr
  b : Ptr
  pid : Ptr
  ix : Ptr

def slots (p len : Ptr) (xs : List SerializedAccSpec) : Slots :=
  ⟨accPtr p xs 0,accPtr p xs 1,accPtr p xs 2,accPtr p xs 3,program p xs len,OwnerPair.message p xs⟩

def inspect (q : Slots) := BudgetChange.headers q.g q.c q.m q.b q.pid
variable {q : Slots}

structure Images (s : SvmState) (q : Slots) (rt : Runtime) (g c m b : Row) : Prop where
  gov : Address.Stored s (keyPtr q.g) g.raw.account.key
  signer : s.readU8 (q.g+ABI.accIsSignerOffset) ≠ 0 ↔ g.raw.signer = true
  cfg : MakerHeader.Image s q.c c.raw
  market : MakerHeader.Image s q.m m.raw
  budget : MakerHeader.Image s q.b b.raw
  writable : s.readU8 (q.b+ABI.accIsWritableOffset) ≠ 0 ↔ b.raw.account.writable = true
  id : Address.Stored s q.pid rt.env.program

theorem images (h : Input s p len xs rt (g::c::m::b::rest)) (diff : distinct g c m b) :
    Images s (slots p len xs) rt g c m b := by
  have a := StartInput.slots h diff
  have size := StartInput.many h
  have width := (StartInput.slot h (r:=b) (by omega) ((StartInput.separate h).mpr diff).2.2.2 rfl).2
  exact ⟨a.payer.info.address,a.payer.signer,
    ⟨a.margin.info,Nat.le_trans a.low a.margin.high,a.margin.data,a.size⟩,
    ⟨a.dest.info,Nat.le_trans a.low a.dest.high,a.dest.data,a.fit⟩,
    ⟨a.system.info,Nat.le_trans a.low a.system.high,a.system.data,by rw [width];exact UInt64.toNat_lt _⟩,
    a.system.writable,a.id⟩

theorem markers (ok : inspect q s = .ok () t) :
    s.mem q.c = ABI.nonDupMarker ∧ s.mem q.m = ABI.nonDupMarker ∧
    s.mem q.b = ABI.nonDupMarker ∧ t = s := by
  simp only [inspect,BudgetChange.headers,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireWritable_ok_iff,requireNonDup_ok_iff,rawLoadU8,SvmStep.ok.injEq] at ok
  obtain ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,cfg,_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,_,mk,_,⟨_,rfl⟩,_,bu,_⟩ := ok
  obtain ⟨a,rfl⟩ := BudgetOpenHeader.marker cfg
  obtain ⟨b,rfl⟩ := BudgetOpenHeader.marker mk
  obtain ⟨c,rfl⟩ := BudgetOpenHeader.marker bu
  grind

theorem checked (im : Images s q rt g c m b) :
    inspect q s = .ok () t ↔ header rt g c m b ∧ t = s := by
  simp only [inspect,BudgetChange.headers,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireWritable_ok_iff,requireNonDup_ok_iff,rawLoadU8,SvmStep.ok.injEq]
  constructor
  · rintro ⟨_,⟨sg,rfl⟩,_,⟨_,rfl⟩,_,cfg,_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,_,mk,_,⟨_,rfl⟩,_,bu,wr,rfl⟩
    obtain ⟨a,rfl⟩ := (BudgetOpenHeader.valid im.cfg im.id (by decide) _).mp cfg
    obtain ⟨x,rfl⟩ := (BudgetOpenHeader.valid im.market im.id (by decide) _).mp mk
    obtain ⟨y,rfl⟩ := (BudgetOpenHeader.valid im.budget im.id (by decide) _).mp bu
    exact ⟨⟨im.signer.mp sg,a,x,y,im.writable.mp wr⟩,rfl⟩
  · rintro ⟨⟨sg,a,x,y,wr⟩,rfl⟩
    exact ⟨_,⟨im.signer.mpr sg,rfl⟩,_,⟨im.cfg.info.marker,rfl⟩,
      _,(BudgetOpenHeader.valid im.cfg im.id (by decide) _).mpr ⟨a,rfl⟩,
      _,_,⟨rfl,rfl⟩,_,⟨im.market.info.marker,rfl⟩,
      _,(BudgetOpenHeader.valid im.market im.id (by decide) _).mpr ⟨x,rfl⟩,
      _,⟨im.budget.info.marker,rfl⟩,
      _,(BudgetOpenHeader.valid im.budget im.id (by decide) _).mpr ⟨y,rfl⟩,
      im.writable.mpr wr,rfl⟩

theorem check (h : Input s p len xs rt (g::c::m::b::rest)) :
    inspect (slots p len xs) s = .ok () t ↔ distinct g c m b ∧ header rt g c m b ∧ t = s := by
  constructor
  · intro op
    have n := StartInput.many h
    obtain ⟨cfg,mk,bu,_⟩ := markers op
    have diff := (StartInput.separate h).mp ⟨StartInput.first h,
      BankDescriptor.original h.bank (by omega) (BankObserved.initial s) cfg,
      BankDescriptor.original h.bank (by omega) (BankObserved.initial s) mk,
      BankDescriptor.original h.bank (by omega) (BankObserved.initial s) bu⟩
    exact ⟨diff,(checked (images h diff)).mp op⟩
  · rintro ⟨diff,yes⟩
    exact (checked (images h diff)).mpr yes

end Program.BudgetChangeHeader
