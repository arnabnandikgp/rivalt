import SweepFeesWire
import TopUpInsuranceHeader

namespace Program.SweepFeesInit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame compose after keyAfter)
open SweepFeesWire (Slots witnesses)
open SweepFeesRule (Bundle environment counter counters)
open AccountView (dataPtr keyPtr ownerPtr)
open OrderRule (Row)
open BankSlot (Slot)
variable {s t u v w : SvmState} {q : Slots} {rt : StartRule.Runtime} {b : Bundle}
    {p pid : Ptr} {r : Row} {n : Nat}

def identify (q : Slots) : SolanaM Unit := do
  SweepFees.markers q.d q.m q.i q.mint q.a q.v
  SweepFees.remaining q.l q.x q.w q.f q.tok
  TopUpInsurance.records q.d q.m q.i q.pid
  TopUpInsurance.assets q.mint q.v q.w q.tok
  SweepFees.lanes q.l q.f q.pid

structure Images (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) : Prop where
  parents : TopUpInsuranceHeader.Parents s q.ins rt b.ins
  tokens : TopUpInsuranceHeader.Tokens s q.ins b.ins
  a : Slot s q.a b.a.raw b.a.funds
  l : Slot s q.l b.l.raw b.l.funds
  x : Slot s q.x b.x.raw b.x.funds
  f : Slot s q.f b.f.raw b.f.funds

theorem first :
    SweepFees.markers q.d q.m q.i q.mint q.a q.v s = .ok () t ↔
    (s.readU8 q.d = ABI.nonDupMarker ∧
    s.readU8 q.m = ABI.nonDupMarker ∧
    s.readU8 q.i = ABI.nonDupMarker ∧
    s.readU8 q.mint = ABI.nonDupMarker ∧
    s.readU8 q.a = ABI.nonDupMarker ∧
    s.readU8 q.v = ABI.nonDupMarker) ∧ t = s := by
  simp [SweepFees.markers,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    SvmState.readU8,rawLoadU8,and_assoc]
  grind

theorem later :
    SweepFees.remaining q.l q.x q.w q.f q.tok s = .ok () t ↔
    (s.readU8 q.l = ABI.nonDupMarker ∧
    s.readU8 q.x = ABI.nonDupMarker ∧
    s.readU8 q.w = ABI.nonDupMarker ∧
    s.readU8 q.f = ABI.nonDupMarker ∧
    s.readU8 q.tok = ABI.nonDupMarker) ∧ t = s := by
  simp [SweepFees.remaining,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    SvmState.readU8,rawLoadU8,and_assoc]
  grind

theorem markers (ok : identify q s = .ok () t) :
    s.readU8 q.d = ABI.nonDupMarker ∧
    s.readU8 q.m = ABI.nonDupMarker ∧
    s.readU8 q.i = ABI.nonDupMarker ∧
    s.readU8 q.mint = ABI.nonDupMarker ∧
    s.readU8 q.a = ABI.nonDupMarker ∧
    s.readU8 q.v = ABI.nonDupMarker ∧
    s.readU8 q.l = ABI.nonDupMarker ∧
    s.readU8 q.x = ABI.nonDupMarker ∧
    s.readU8 q.w = ABI.nonDupMarker ∧
    s.readU8 q.f = ABI.nonDupMarker ∧
    s.readU8 q.tok = ABI.nonDupMarker := by
  simp only [identify,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,early,v,rest,_⟩ := ok
  obtain ⟨⟨d,m,i,mint,a,vault⟩,rfl⟩ := first.mp early
  exact ⟨d,m,i,mint,a,vault,(later.mp rest).1⟩

variable (im : Images s q rt b)
include im

theorem lanes : SweepFees.lanes q.l q.f q.pid s = .ok () t ↔
    SweepFeesRule.lanes rt b ∧ t = s := by
  have view {a : Ptr} {raw : Raw} {v : Ptr} (f : Slot s a raw v) : MakerHeader.Image s a raw :=
    ⟨f.info,Nat.le_trans im.parents.low f.high,f.data,by
      have := f.data.1
      have := f.high
      have : 0 < ACC_MEM_LO.toNat := by decide
      omega⟩
  have led := MarketReservesHeader.record (r:=b.l) (n:=76) (tag:=0x9b8205a5585c3a7f)
    (view im.l) im.l.balance im.parents.program (by decide)
  have fees := MarketReservesHeader.record (r:=b.f) (n:=69) (tag:=0xdbdd449ca22fbbe7)
    (view im.f) im.f.balance im.parents.program (by decide)
  simp only [SweepFees.lanes,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff]
  constructor
  · rintro ⟨u,one,v,wr,w,two,wf,eq⟩
    obtain ⟨l,rfl⟩ := (led _).mp one
    obtain ⟨wl,rfl⟩ := wr
    obtain ⟨f,rfl⟩ := (fees _).mp two
    exact ⟨⟨l,im.l.writable.mp wl,f,im.f.writable.mp wf⟩,eq⟩
  · rintro ⟨⟨l,wl,f,wf⟩,rfl⟩
    exact ⟨_,(led _).mpr ⟨l,rfl⟩,_,⟨im.l.writable.mpr wl,rfl⟩,
      _,(fees _).mpr ⟨f,rfl⟩,im.f.writable.mpr wf,rfl⟩

theorem headerChecked : identify q s = .ok () t ↔ SweepFeesRule.header rt b ∧ t = s := by
  simp only [identify,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨u,one,v,two,w,three,z,four,five⟩
    obtain ⟨_,rfl⟩ := first.mp one
    obtain ⟨_,rfl⟩ := later.mp two
    obtain ⟨rec,rfl⟩ := (TopUpInsuranceHeader.records im.parents).mp three
    obtain ⟨assets,rfl⟩ := (TopUpInsuranceHeader.assetsChecked im.tokens).mp four
    obtain ⟨valid,eq⟩ := (lanes im).mp five
    exact ⟨⟨rec,assets,valid⟩,eq⟩
  · rintro ⟨⟨rec,assets,valid⟩,eq⟩
    subst t
    exact ⟨s,first.mpr ⟨⟨im.parents.domain.info.marker,im.parents.market.info.marker,
      im.parents.ins.info.marker,im.tokens.mint.info.marker,im.a.info.marker,
      im.tokens.vault.info.marker⟩,rfl⟩,
      s,later.mpr ⟨⟨im.l.info.marker,im.x.info.marker,im.tokens.source.info.marker,
        im.f.info.marker,im.tokens.token.info.marker⟩,rfl⟩,
      s,(TopUpInsuranceHeader.records im.parents).mpr ⟨rec,rfl⟩,
      s,(TopUpInsuranceHeader.assetsChecked im.tokens).mpr ⟨assets,rfl⟩,
      (lanes im).mpr ⟨valid,rfl⟩⟩

end Program.SweepFeesInit
