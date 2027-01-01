import FlatDefaultWire
import AdlPermitHeader
import TopUpInsuranceHeader
import StartInput

namespace Program.FlatDefaultInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open BankSlot (Slot)
open StartInput (Input)
open BankTable (descriptor member)

structure Images (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  program : Address.Stored s q.pid rt.env.program
  d : Slot s q.d b.d.raw b.d.funds
  m : Slot s q.m b.m.raw b.m.funds
  st : Slot s q.st b.st.raw b.st.funds
  risk : Slot s q.risk b.risk.raw b.risk.funds
  ma : Slot s q.ma b.ma.raw b.ma.funds
  ip : Slot s q.ip b.ip.raw b.ip.funds
  layout : Slot s q.layout b.layout.raw b.layout.funds
  r : Slot s q.r b.r.raw b.r.funds
  i : Slot s q.i b.i.raw b.i.funds
  mint : Slot s q.mint b.mint.raw b.mint.funds
  a : Slot s q.a b.a.raw b.a.funds
  v : Slot s q.v b.v.raw b.v.funds
  l : Slot s q.l b.l.raw b.l.funds
  x : Slot s q.x b.x.raw b.x.funds
  w : Slot s q.w b.w.raw b.w.funds
  pool : Slot s q.pool b.pool.raw b.pool.funds
  j : Slot s q.j b.j.raw b.j.funds
  e : Slot s q.e b.e.raw b.e.funds
  tok : Slot s q.tok b.tok.raw b.tok.funds

theorem Images.adl (im : Images s q rt b) : AdlPermitHeader.Images s q.adl rt b.adl :=
  ⟨im.low,im.program,im.x,im.d,im.m,im.st,im.i,im.risk,im.e,im.ma,im.ip,im.layout,im.r,im.j,im.tok⟩

theorem Images.parents (im : Images s q rt b) : TopUpInsuranceHeader.Parents s q.ins rt b.ins :=
  ⟨im.low,im.program,im.d,im.m,im.i⟩

theorem Images.tokens (im : Images s q rt b) : TopUpInsuranceHeader.Tokens s q.ins b.ins :=
  ⟨im.mint,im.v,im.w,im.tok⟩

open FlatDefaultAccounts (client tail original)
def identify (q : Slots) : SolanaM Unit := do
  client q.d q.m q.st q.risk q.ma q.ip q.layout q.r
  FlatDefaultAccounts.reserves q.i q.mint q.a q.v q.l q.x q.w
  tail q.pool q.j q.e q.tok

theorem clientOk :
    FlatDefaultAccounts.client q.d q.m q.st q.risk q.ma q.ip q.layout q.r s = .ok () t ↔
    (s.readU8 q.d = ABI.nonDupMarker ∧
    s.readU8 q.m = ABI.nonDupMarker ∧
    s.readU8 q.st = ABI.nonDupMarker ∧
    s.readU8 q.risk = ABI.nonDupMarker ∧
    s.readU8 q.ma = ABI.nonDupMarker ∧
    s.readU8 q.ip = ABI.nonDupMarker ∧
    s.readU8 q.layout = ABI.nonDupMarker ∧
    s.readU8 q.r = ABI.nonDupMarker) ∧ t = s := by
  simp [FlatDefaultAccounts.client,original,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    SvmState.readU8,rawLoadU8,and_assoc]
  grind

theorem reservesOk :
    FlatDefaultAccounts.reserves q.i q.mint q.a q.v q.l q.x q.w s = .ok () t ↔
    (s.readU8 q.i = ABI.nonDupMarker ∧
    s.readU8 q.mint = ABI.nonDupMarker ∧
    s.readU8 q.a = ABI.nonDupMarker ∧
    s.readU8 q.v = ABI.nonDupMarker ∧
    s.readU8 q.l = ABI.nonDupMarker ∧
    s.readU8 q.x = ABI.nonDupMarker ∧
    s.readU8 q.w = ABI.nonDupMarker) ∧ t = s := by
  simp [FlatDefaultAccounts.reserves,original,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    SvmState.readU8,rawLoadU8,and_assoc]
  grind

theorem tailOk :
    FlatDefaultAccounts.tail q.pool q.j q.e q.tok s = .ok () t ↔
    (s.readU8 q.pool = ABI.nonDupMarker ∧
    s.readU8 q.j = ABI.nonDupMarker ∧
    s.readU8 q.e = ABI.nonDupMarker ∧
    s.readU8 q.tok = ABI.nonDupMarker) ∧ t = s := by
  simp [FlatDefaultAccounts.tail,original,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    SvmState.readU8,rawLoadU8,and_assoc]
  grind

theorem markers (ok : identify q s = .ok () t) :
    s.readU8 q.d = ABI.nonDupMarker ∧
    s.readU8 q.m = ABI.nonDupMarker ∧
    s.readU8 q.st = ABI.nonDupMarker ∧
    s.readU8 q.risk = ABI.nonDupMarker ∧
    s.readU8 q.ma = ABI.nonDupMarker ∧
    s.readU8 q.ip = ABI.nonDupMarker ∧
    s.readU8 q.layout = ABI.nonDupMarker ∧
    s.readU8 q.r = ABI.nonDupMarker ∧
    s.readU8 q.i = ABI.nonDupMarker ∧
    s.readU8 q.mint = ABI.nonDupMarker ∧
    s.readU8 q.a = ABI.nonDupMarker ∧
    s.readU8 q.v = ABI.nonDupMarker ∧
    s.readU8 q.l = ABI.nonDupMarker ∧
    s.readU8 q.x = ABI.nonDupMarker ∧
    s.readU8 q.w = ABI.nonDupMarker ∧
    s.readU8 q.pool = ABI.nonDupMarker ∧
    s.readU8 q.j = ABI.nonDupMarker ∧
    s.readU8 q.e = ABI.nonDupMarker ∧
    s.readU8 q.tok = ABI.nonDupMarker := by
  simp only [identify,bind_ok_iff,OwnerContext.one,clientOk,reservesOk,tailOk] at ok
  obtain ⟨_,⟨c,rfl⟩,_,⟨r,rfl⟩,z,_⟩ := ok
  exact ⟨c.1,c.2.1,c.2.2.1,c.2.2.2.1,c.2.2.2.2.1,c.2.2.2.2.2.1,c.2.2.2.2.2.2.1,c.2.2.2.2.2.2.2,r.1,r.2.1,r.2.2.1,r.2.2.2.1,r.2.2.2.2.1,r.2.2.2.2.2.1,r.2.2.2.2.2.2,z⟩

theorem complete (im : Images s q rt b) : identify q s = .ok () s := by
  simp only [identify,bind_ok_iff,OwnerContext.one]
  exact ⟨_,clientOk.mpr ⟨⟨im.d.info.marker,im.m.info.marker,im.st.info.marker,im.risk.info.marker,im.ma.info.marker,im.ip.info.marker,im.layout.info.marker,im.r.info.marker⟩,rfl⟩,
    _,reservesOk.mpr ⟨⟨im.i.info.marker,im.mint.info.marker,im.a.info.marker,im.v.info.marker,im.l.info.marker,im.x.info.marker,im.w.info.marker⟩,rfl⟩,
    tailOk.mpr ⟨⟨im.pool.info.marker,im.j.info.marker,im.e.info.marker,im.tok.info.marker⟩,rfl⟩⟩

theorem still (ok : identify q s = .ok () t) : t = s := by
  simp only [identify,bind_ok_iff,OwnerContext.one,clientOk,reservesOk,tailOk] at ok
  obtain ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,rfl⟩ := ok
  rfl

theorem comparisons : distinct b = true ↔
    BankAlias.Distinct (OrderInput.name b.list) 19 := by
  simp only [distinct,List.all_eq_true,List.mem_range,bne_iff_ne,BankAlias.Distinct]

variable (h : Input s p len xs rt b.list)
include h

theorem count : xs.length = 19 := h.count.symm

theorem separate : distinct b = true ↔ ∀ i, i < 19 → (descriptor xs i).isDup = false := by
  have size : 19 = xs.length := h.count
  rw [comparisons,size]
  exact (BankAlias.distinct h.canonical).symm

theorem initial (ok : identify (slots p len xs) s = .ok () t) : distinct b = true := by
  have size := count h
  obtain ⟨v0,v1,v2,v3,v4,v5,v6,v7,v8,v9,v10,v11,v12,v13,v14,v15,v16,v17,v18⟩ := markers ok
  apply (separate h).mpr
  intro i lt
  apply BankDescriptor.original h.bank (by omega) (BankObserved.initial s)
  rcases (show i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 ∨ i = 9 ∨ i = 10 ∨ i = 11 ∨ i = 12 ∨ i = 13 ∨ i = 14 ∨ i = 15 ∨ i = 16 ∨ i = 17 ∨ i = 18 by omega)
      with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact v0
  · exact v1
  · exact v2
  · exact v3
  · exact v4
  · exact v5
  · exact v6
  · exact v7
  · exact v8
  · exact v9
  · exact v10
  · exact v11
  · exact v12
  · exact v13
  · exact v14
  · exact v15
  · exact v16
  · exact v17
  · exact v18

theorem slot {i : Nat} {r : Row} (hi : i < 19) (orig : (descriptor xs i).isDup = false)
    (eq : b.list[i]? = some r) :
    Slot s (accPtr p xs i) r.raw r.funds ∧ r.raw.data.length = (descriptor xs i).dataLen.toNat := by
  have idx : i < xs.length := by rw [count h];exact hi
  rw [Option.some.inj (eq.symm.trans (h.original i idx orig))]
  exact ⟨(BankSlot.setup h.bank.wire h.bank.low (BankTable.member idx) orig).1,BankTable.size⟩

theorem images (diff : distinct b = true) : Images s (slots p len xs) rt b := by
  have o := (separate h).mp diff
  have account (i : Nat) (r : Row) (lt : i < 19) (eq : b.list[i]? = some r) :=
    (slot h (i:=i) lt (o i lt) eq).1
  exact ⟨h.bank.low,by rw [←h.receiver];exact (BankLayout.instruction h.bank.wire h.bank.low).2.2,
    account 0 b.d (by decide) rfl,
    account 1 b.m (by decide) rfl,
    account 2 b.st (by decide) rfl,
    account 3 b.risk (by decide) rfl,
    account 4 b.ma (by decide) rfl,
    account 5 b.ip (by decide) rfl,
    account 6 b.layout (by decide) rfl,
    account 7 b.r (by decide) rfl,
    account 8 b.i (by decide) rfl,
    account 9 b.mint (by decide) rfl,
    account 10 b.a (by decide) rfl,
    account 11 b.v (by decide) rfl,
    account 12 b.l (by decide) rfl,
    account 13 b.x (by decide) rfl,
    account 14 b.w (by decide) rfl,
    account 15 b.pool (by decide) rfl,
    account 16 b.j (by decide) rfl,
    account 17 b.e (by decide) rfl,
    account 18 b.tok (by decide) rfl⟩

end Program.FlatDefaultInput
