import CohortCloseWire
import FlatDefaultHeader

namespace Program.CohortCloseMarkers
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CohortCloseRule
open CohortCloseWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows tail post out : List Row} {b : Bundle} {q : Slots}

open BankSlot (Slot)
open StartInput (Input)
open BankTable (descriptor member)

def identify (q : Slots) : SolanaM Unit :=
  CohortCloseAccounts.distinct q.payer q.d q.m q.i q.mint q.a q.v q.l q.x q.w
    q.pool q.j q.tok q.st q.risk q.ly q.ma q.ip q.ex q.c q.r q.g q.sys

structure Images (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  program : Address.Stored s q.pid rt.env.program
  payer : Slot s q.payer b.payer.raw b.payer.funds
  d : Slot s q.d b.d.raw b.d.funds
  m : Slot s q.m b.m.raw b.m.funds
  i : Slot s q.i b.i.raw b.i.funds
  mint : Slot s q.mint b.mint.raw b.mint.funds
  a : Slot s q.a b.a.raw b.a.funds
  v : Slot s q.v b.v.raw b.v.funds
  l : Slot s q.l b.l.raw b.l.funds
  x : Slot s q.x b.x.raw b.x.funds
  w : Slot s q.w b.w.raw b.w.funds
  pool : Slot s q.pool b.pool.raw b.pool.funds
  j : Slot s q.j b.j.raw b.j.funds
  tok : Slot s q.tok b.tok.raw b.tok.funds
  st : Slot s q.st b.st.raw b.st.funds
  risk : Slot s q.risk b.risk.raw b.risk.funds
  ly : Slot s q.ly b.ly.raw b.ly.funds
  ma : Slot s q.ma b.ma.raw b.ma.funds
  ip : Slot s q.ip b.ip.raw b.ip.funds
  ex : Slot s q.ex b.ex.raw b.ex.funds
  c : Slot s q.c b.c.raw b.c.funds
  r : Slot s q.r b.r.raw b.r.funds
  g : Slot s q.g b.g.raw b.g.funds
  sys : Slot s q.sys b.sys.raw b.sys.funds

theorem Images.flat (im : Images s q rt b) : FlatDefaultInput.Images s q.cash rt b.cash :=
  ⟨im.low,im.program,im.d,im.m,im.st,im.risk,im.ma,im.ip,im.ly,im.ex,im.i,im.mint,im.a,im.v,
    im.l,im.x,im.w,im.pool,im.j,im.c,im.tok⟩

def original (s : SvmState) (q : Slots) :=
  s.readU8 q.payer = ABI.nonDupMarker ∧
  s.readU8 q.d = ABI.nonDupMarker ∧
  s.readU8 q.m = ABI.nonDupMarker ∧
  s.readU8 q.i = ABI.nonDupMarker ∧
  s.readU8 q.mint = ABI.nonDupMarker ∧
  s.readU8 q.a = ABI.nonDupMarker ∧
  s.readU8 q.v = ABI.nonDupMarker ∧
  s.readU8 q.l = ABI.nonDupMarker ∧
  s.readU8 q.x = ABI.nonDupMarker ∧
  s.readU8 q.w = ABI.nonDupMarker ∧
  s.readU8 q.pool = ABI.nonDupMarker ∧
  s.readU8 q.j = ABI.nonDupMarker ∧
  s.readU8 q.tok = ABI.nonDupMarker ∧
  s.readU8 q.st = ABI.nonDupMarker ∧
  s.readU8 q.risk = ABI.nonDupMarker ∧
  s.readU8 q.ly = ABI.nonDupMarker ∧
  s.readU8 q.ma = ABI.nonDupMarker ∧
  s.readU8 q.ip = ABI.nonDupMarker ∧
  s.readU8 q.ex = ABI.nonDupMarker ∧
  s.readU8 q.c = ABI.nonDupMarker ∧
  s.readU8 q.r = ABI.nonDupMarker ∧
  s.readU8 q.g = ABI.nonDupMarker ∧
  s.readU8 q.sys = ABI.nonDupMarker

theorem Images.original (h : Images s q rt b) : CohortCloseMarkers.original s q :=
  ⟨h.payer.info.marker,h.d.info.marker,h.m.info.marker,h.i.info.marker,
    h.mint.info.marker,h.a.info.marker,h.v.info.marker,h.l.info.marker,
    h.x.info.marker,h.w.info.marker,h.pool.info.marker,h.j.info.marker,
    h.tok.info.marker,h.st.info.marker,h.risk.info.marker,h.ly.info.marker,
    h.ma.info.marker,h.ip.info.marker,h.ex.info.marker,h.c.info.marker,
    h.r.info.marker,h.g.info.marker,h.sys.info.marker⟩

theorem readOnly :
    CohortCloseAccounts.readOnly p s = .ok () t ↔ s.readU8 p = ABI.nonDupMarker ∧ t = s := by
  simp [CohortCloseAccounts.readOnly,bind_ok_iff,rawLoadU8,requireNonDup_ok_iff,SvmState.readU8]
  grind

theorem markers : identify q s = .ok () t ↔ original s q ∧
    s.readU8 (q.payer+ABI.accIsSignerOffset) ≠ 0 ∧
    s.readU8 (q.payer+ABI.accIsWritableOffset) ≠ 0 ∧ PrefundFee.system q.sys s = .ok () t := by
  simp [identify,CohortCloseAccounts.distinct,bind_ok_iff,OwnerContext.one,readOnly,
    rawLoadU8,requireNonDup_ok_iff,requireSigner_ok_iff,requireWritable_ok_iff,
    original,SvmState.readU8,and_assoc]
  grind

theorem checked (im : Images s q rt b) :
    identify q s = .ok () t ↔ MarketReservesPay.Valid b.payer b.sys ∧ t = s := by
  rw [markers,and_iff_right im.original,im.payer.signer,im.payer.writable,MarketReservesHeader.sys im.sys]
  simp only [MarketReservesPay.Valid,and_assoc]

end Program.CohortCloseMarkers
