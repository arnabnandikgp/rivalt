import ReceiptMaterialWire
import ReceiptFinalInput

namespace Program.ReceiptMaterialInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptMaterialRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptMaterialWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open BankSlot (Slot)
open StartInput (Input)
open BankTable (descriptor member)

theorem length (b : Bundle) : b.list.length = b.size := by
  cases a : b.extra <;> simp [Bundle.list,Bundle.size,a]
theorem bounds (b : Bundle) : 8 ≤ b.size ∧ b.size ≤ 9 := by
  cases a : b.extra <;> simp [Bundle.size,a]

structure Images (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  program : Address.Stored s q.pid rt.env.program
  count : q.count = UInt64.ofNat b.size
  d : Slot s q.d b.d.raw b.d.funds
  m : Slot s q.m b.m.raw b.m.funds
  ma : Slot s q.ma b.ma.raw b.ma.funds
  ip : Slot s q.ip b.ip.raw b.ip.funds
  ex : Slot s q.ex b.ex.raw b.ex.funds
  l : Slot s q.l b.l.raw b.l.funds
  r : Slot s q.r b.r.raw b.r.funds
  g : Slot s q.g b.g.raw b.g.funds
  res : b.extra = true → Slot s q.res b.res.raw b.res.funds

theorem Images.cash (h : Images s q rt b) : ReceiptFinalInput.Images s q.cash rt b.cash :=
  ⟨h.low,h.program,h.d,h.m,h.r,h.r,h.r,h.r,h.l,h.r,h.r,h.r,h.r,h.r,h.r,h.g⟩

def identify (q : Slots) :=
  ReceiptMaterialAccounts.markers q.d q.m q.ma q.ip q.ex q.l q.r q.g q.res q.count

theorem test :
    identify q s = .ok () t ↔
    (s.readU8 q.d = ABI.nonDupMarker ∧
    s.readU8 q.m = ABI.nonDupMarker ∧
    s.readU8 q.ma = ABI.nonDupMarker ∧
    s.readU8 q.ip = ABI.nonDupMarker ∧
    s.readU8 q.ex = ABI.nonDupMarker ∧
    s.readU8 q.l = ABI.nonDupMarker ∧
    s.readU8 q.r = ABI.nonDupMarker ∧
    s.readU8 q.g = ABI.nonDupMarker ∧
    (q.count = 9 → s.readU8 q.res = ABI.nonDupMarker)) ∧ t = s := by
  by_cases h : q.count = 9
  · simp [identify,ReceiptMaterialAccounts.markers,h,bind_ok_iff,OwnerContext.one,
      requireNonDup_ok_iff,SvmState.readU8,rawLoadU8,and_assoc]
    <;> grind
  · simp [identify,ReceiptMaterialAccounts.markers,h,bind_ok_iff,OwnerContext.one,
      requireNonDup_ok_iff,SvmState.readU8,rawLoadU8,and_assoc]
    <;> grind

theorem nine (eq : q.count = UInt64.ofNat b.size) : q.count = 9 ↔ b.extra = true := by
  rw [eq];cases ex : b.extra <;> simp [Bundle.size,ex]

theorem complete (im : Images s q rt b) : identify q s = .ok () s :=
  test.mpr ⟨⟨im.d.info.marker,
    im.m.info.marker,
    im.ma.info.marker,
    im.ip.info.marker,
    im.ex.info.marker,
    im.l.info.marker,
    im.r.info.marker,
    im.g.info.marker,
    fun h => (im.res ((nine im.count).mp h)).info.marker⟩,rfl⟩

theorem still (ok : identify q s = .ok () t) : t = s := (test.mp ok).2

theorem comparisons : distinct b = true ↔
    BankAlias.Distinct (OrderInput.name b.list) b.size := by
  simp only [distinct,List.all_eq_true,List.mem_range,bne_iff_ne,BankAlias.Distinct]

variable (h : Input s p len xs rt b.list)
include h

theorem count : xs.length = b.size := by
  rw [← h.count]
  exact length b

theorem separate : distinct b = true ↔ ∀ i, i < b.size → (descriptor xs i).isDup = false := by
  have size : b.size = xs.length := (count h).symm
  rw [comparisons,size]
  exact (BankAlias.distinct h.canonical).symm

theorem initial (ok : identify (slots p len xs) s = .ok () t) : distinct b = true := by
  have size := count h
  have := bounds b
  obtain ⟨v0,v1,v2,v3,v4,v5,v6,v7,v8⟩ := (test.mp ok).1
  apply (separate h).mpr
  intro i lt
  apply BankDescriptor.original h.bank (by omega) (BankObserved.initial s)
  rcases (show i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 by omega)
      with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact v0
  · exact v1
  · exact v2
  · exact v3
  · exact v4
  · exact v5
  · exact v6
  · exact v7
  · exact v8 (by change UInt64.ofNat xs.length = 9;rw [show xs.length = 9 by omega];rfl)

theorem slot {i : Nat} {r : Row} (hi : i < b.size) (orig : (descriptor xs i).isDup = false)
    (eq : b.list[i]? = some r) :
    Slot s (accPtr p xs i) r.raw r.funds ∧ r.raw.data.length = (descriptor xs i).dataLen.toNat := by
  have idx : i < xs.length := by rw [count h];exact hi
  rw [Option.some.inj (eq.symm.trans (h.original i idx orig))]
  exact ⟨(BankSlot.setup h.bank.wire h.bank.low (BankTable.member idx) orig).1,BankTable.size⟩

theorem images (diff : distinct b = true) : Images s (slots p len xs) rt b := by
  have o := (separate h).mp diff
  have account (i : Nat) (r : Row) (lt : i < b.size) (eq : b.list[i]? = some r) :=
    (slot h (i:=i) lt (o i lt) eq).1
  have := bounds b
  refine ⟨h.bank.low,by rw [← h.receiver];exact (BankLayout.instruction h.bank.wire h.bank.low).2.2,
    congrArg UInt64.ofNat (count h),
    account 0 b.d (by omega) rfl,
    account 1 b.m (by omega) rfl,
    account 2 b.ma (by omega) rfl,
    account 3 b.ip (by omega) rfl,
    account 4 b.ex (by omega) rfl,
    account 5 b.l (by omega) rfl,
    account 6 b.r (by omega) rfl,
    account 7 b.g (by omega) rfl,
    fun ex => account 8 b.res (by simp [Bundle.size,ex]) (by simp [Bundle.list,ex])⟩

end Program.ReceiptMaterialInput
