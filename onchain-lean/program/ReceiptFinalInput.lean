import ReceiptFinalWire
import FlatDefaultInput
import SweepFeesInit

namespace Program.ReceiptFinalInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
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
  r : Slot s q.r b.r.raw b.r.funds
  g : Slot s q.g b.g.raw b.g.funds

theorem Images.cash (h : Images s q rt b) : FlatDefaultInput.Images s q.cash rt b.cash :=
  ⟨h.low,h.program,h.d,h.m,h.r,h.r,h.r,h.r,h.r,h.r,h.i,h.mint,h.a,h.v,h.l,h.x,h.w,
    h.pool,h.j,h.g,h.tok⟩

def identify (q : Slots) : SolanaM Unit := do
  SweepFees.markers q.d q.m q.i q.mint q.a q.v
  ReceiptFinalAccounts.remaining q.l q.x q.w q.pool q.j q.tok q.r q.g

theorem test :
    identify q s = .ok () t ↔
    (s.readU8 q.d = ABI.nonDupMarker ∧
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
    s.readU8 q.r = ABI.nonDupMarker ∧
    s.readU8 q.g = ABI.nonDupMarker) ∧ t = s := by
  have first (v : SvmState) :
      SweepFees.markers q.d q.m q.i q.mint q.a q.v s = .ok () v ↔
      (s.readU8 q.d = ABI.nonDupMarker ∧
    s.readU8 q.m = ABI.nonDupMarker ∧
    s.readU8 q.i = ABI.nonDupMarker ∧
    s.readU8 q.mint = ABI.nonDupMarker ∧
    s.readU8 q.a = ABI.nonDupMarker ∧
    s.readU8 q.v = ABI.nonDupMarker) ∧ v = s := SweepFeesInit.first (q:=q.cash.cash)
  have last (u : SvmState) :
      ReceiptFinalAccounts.remaining q.l q.x q.w q.pool q.j q.tok q.r q.g s = .ok () u ↔
      (s.readU8 q.l = ABI.nonDupMarker ∧
    s.readU8 q.x = ABI.nonDupMarker ∧
    s.readU8 q.w = ABI.nonDupMarker ∧
    s.readU8 q.pool = ABI.nonDupMarker ∧
    s.readU8 q.j = ABI.nonDupMarker ∧
    s.readU8 q.tok = ABI.nonDupMarker ∧
    s.readU8 q.r = ABI.nonDupMarker ∧
    s.readU8 q.g = ABI.nonDupMarker) ∧ u = s := by
    simp [ReceiptFinalAccounts.remaining,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
      SvmState.readU8,rawLoadU8,and_assoc]
    grind
  simp only [identify,bind_ok_iff,OwnerContext.one,first]
  constructor
  · rintro ⟨_,⟨a,rfl⟩,c⟩
    obtain ⟨d,e⟩ := (last _).mp c
    exact ⟨⟨a.1,a.2.1,a.2.2.1,a.2.2.2.1,a.2.2.2.2.1,a.2.2.2.2.2,d⟩,e⟩
  · rintro ⟨⟨a,b,c,d,e,f,g⟩,h⟩
    exact ⟨s,⟨⟨a,b,c,d,e,f⟩,rfl⟩,(last _).mpr ⟨g,h⟩⟩

theorem complete (im : Images s q rt b) : identify q s = .ok () s :=
  test.mpr ⟨⟨im.d.info.marker,im.m.info.marker,im.i.info.marker,im.mint.info.marker,im.a.info.marker,im.v.info.marker,im.l.info.marker,im.x.info.marker,im.w.info.marker,im.pool.info.marker,im.j.info.marker,im.tok.info.marker,im.r.info.marker,im.g.info.marker⟩,rfl⟩

theorem still (ok : identify q s = .ok () t) : t = s := (test.mp ok).2

theorem comparisons : distinct b = true ↔
    BankAlias.Distinct (OrderInput.name b.list) 14 := by
  simp only [distinct,List.all_eq_true,List.mem_range,bne_iff_ne,BankAlias.Distinct]

variable (h : Input s p len xs rt b.list)
include h

theorem count : xs.length = 14 := h.count.symm

theorem separate : distinct b = true ↔ ∀ i, i < 14 → (descriptor xs i).isDup = false := by
  have size : 14 = xs.length := h.count
  rw [comparisons,size]
  exact (BankAlias.distinct h.canonical).symm

theorem initial (ok : identify (slots p len xs) s = .ok () t) : distinct b = true := by
  have size := count h
  obtain ⟨v0,v1,v2,v3,v4,v5,v6,v7,v8,v9,v10,v11,v12,v13⟩ := (test.mp ok).1
  apply (separate h).mpr
  intro i lt
  apply BankDescriptor.original h.bank (by omega) (BankObserved.initial s)
  rcases (show i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 ∨ i = 9 ∨ i = 10 ∨ i = 11 ∨ i = 12 ∨ i = 13 by omega)
      with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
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

theorem slot {i : Nat} {r : Row} (hi : i < 14) (orig : (descriptor xs i).isDup = false)
    (eq : b.list[i]? = some r) :
    Slot s (accPtr p xs i) r.raw r.funds ∧ r.raw.data.length = (descriptor xs i).dataLen.toNat := by
  have idx : i < xs.length := by rw [count h];exact hi
  rw [Option.some.inj (eq.symm.trans (h.original i idx orig))]
  exact ⟨(BankSlot.setup h.bank.wire h.bank.low (BankTable.member idx) orig).1,BankTable.size⟩

theorem images (diff : distinct b = true) : Images s (slots p len xs) rt b := by
  have o := (separate h).mp diff
  have account (i : Nat) (r : Row) (lt : i < 14) (eq : b.list[i]? = some r) :=
    (slot h (i:=i) lt (o i lt) eq).1
  exact ⟨h.bank.low,by rw [←h.receiver];exact (BankLayout.instruction h.bank.wire h.bank.low).2.2,
    account 0 b.d (by decide) rfl,
    account 1 b.m (by decide) rfl,
    account 2 b.i (by decide) rfl,
    account 3 b.mint (by decide) rfl,
    account 4 b.a (by decide) rfl,
    account 5 b.v (by decide) rfl,
    account 6 b.l (by decide) rfl,
    account 7 b.x (by decide) rfl,
    account 8 b.w (by decide) rfl,
    account 9 b.pool (by decide) rfl,
    account 10 b.j (by decide) rfl,
    account 11 b.tok (by decide) rfl,
    account 12 b.r (by decide) rfl,
    account 13 b.g (by decide) rfl⟩

end Program.ReceiptFinalInput
