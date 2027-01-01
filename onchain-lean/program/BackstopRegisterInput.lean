import BackstopRegisterHeader

namespace Program.BackstopRegisterInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open BackstopRegisterRule
variable {f : Fixed}
open BackstopRegisterHeader (Images)
open BackstopRegisterWire (Slots slots)
open StartInput (Input)
variable {q : Slots}
open BankTable (descriptor member)

def Original (xs : List SerializedAccSpec) :=
  ∀ i, i < 11 → (descriptor xs i).isDup = false

variable (h : Input s p len xs rt (f.list rest))
include h

theorem many : 11 ≤ xs.length := by
  rw [←h.count,Fixed.list]
  simp

theorem unique : Original xs ↔ distinct f = true := by
  have sz := many h
  have name (i : Nat) (lt : i < 11) :
      OrderInput.name (f.list rest) i = OrderInput.name (f.list []) i := by
    rcases show i=0 ∨ i=1 ∨ i=2 ∨ i=3 ∨ i=4 ∨ i=5 ∨ i=6 ∨ i=7 ∨ i=8 ∨ i=9 ∨ i=10 by omega with
      rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl <;> rfl
  simp only [distinct,List.all_eq_true,List.mem_range,bne_iff_ne]
  constructor
  · intro orig i hi j hj eq
    rw [←name i hi,←name j (by omega)] at eq
    have dup := (h.canonical.repeated i (by omega)).mpr ⟨j,hj,eq⟩
    rw [orig i hi] at dup
    contradiction
  · intro diff i hi
    rw [Bool.eq_false_iff,ne_eq,h.canonical.repeated i (by omega)]
    rintro ⟨j,hj,eq⟩
    rw [name i hi,name j (by omega)] at eq
    exact diff i hi j hj eq

theorem original (op : BackstopRegisterWire.check (slots p len xs) s = .ok () t) :
    Original xs := by
  have sz := many h
  obtain ⟨a,b,c,d,e,f',g,h',i',j⟩ := BackstopRegisterHeader.markers op
  have orig (i : Nat) (lt : i < 11) (k : s.mem (accPtr p xs i) = ABI.nonDupMarker) :=
    BankDescriptor.original h.bank (i:=i) (by omega) (BankObserved.initial s) k
  intro i lt
  rcases show i=0 ∨ i=1 ∨ i=2 ∨ i=3 ∨ i=4 ∨ i=5 ∨ i=6 ∨ i=7 ∨ i=8 ∨ i=9 ∨ i=10 by omega with
    rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · rw [Bool.eq_false_iff,ne_eq,h.canonical.repeated 0 (by omega)]
    rintro ⟨j,hj,_⟩
    omega
  · exact orig 1 lt a
  · exact orig 2 lt b
  · exact orig 3 lt c
  · exact orig 4 lt d
  · exact orig 5 lt e
  · exact orig 6 lt f'
  · exact orig 7 lt g
  · exact orig 8 lt h'
  · exact orig 9 lt i'
  · exact orig 10 lt j
variable (orig : Original xs)
include orig

theorem slot {i : Nat} {r : Row} (lt : i < 11) (eq : (f.list rest)[i]? = some r) :
    BankSlot.Slot s (accPtr p xs i) r.raw r.funds ∧
    r.raw.data.length = (descriptor xs i).dataLen.toNat := by
  have idx := Nat.lt_of_lt_of_le lt (many h)
  rw [Option.some.inj (eq.symm.trans (h.original i idx (orig i lt)))]
  exact ⟨(BankSlot.setup h.bank.wire h.bank.low (member idx) (orig i lt)).1,BankTable.size⟩

theorem images : Images s (slots p len xs) rt f := by
  have image (i : Nat) (r : Row) (lt : i < 11) (eq : (f.list rest)[i]? = some r) :
      MakerHeader.Image s (accPtr p xs i) r.raw := by
    obtain ⟨one,size⟩ := slot h orig lt eq
    exact ⟨one.info,Nat.le_trans h.bank.low one.high,one.data,by rw [size];exact UInt64.toNat_lt _⟩

  exact ⟨(slot h orig (i:=0) (r:=f.g) (by decide) rfl).1,
    (slot h orig (i:=1) (r:=f.o) (by decide) rfl).1,
    image 2 _ (by decide) rfl,
    image 3 _ (by decide) rfl,
    image 4 _ (by decide) rfl,
    image 5 _ (by decide) rfl,
    image 6 _ (by decide) rfl,
    (slot h orig (i:=5) (r:=f.b) (by decide) rfl).1.writable,
    (slot h orig (i:=6) (r:=f.src) (by decide) rfl).1.writable,
    (slot h orig (i:=7) (r:=f.root) (by decide) rfl).1,
    (slot h orig (i:=8) (r:=f.pos) (by decide) rfl).1,
    (slot h orig (i:=9) (r:=f.cap) (by decide) rfl).1,
    (slot h orig (i:=10) (r:=f.sys) (by decide) rfl).1,
    by rw [←h.receiver];exact (BankLayout.instruction h.bank.wire h.bank.low).2.2,h.bank.low⟩

omit orig in
theorem checked : BackstopRegisterWire.check (slots p len xs) s = .ok () t ↔
    distinct f = true ∧ header rt f ∧ t = s := by
  constructor
  · intro op
    have uniqueSlots := original h op
    exact ⟨(unique h).mp uniqueSlots,(BackstopRegisterHeader.checked (images h uniqueSlots)).mp op⟩
  · rintro ⟨diff,op⟩
    exact (BackstopRegisterHeader.checked (images h ((unique h).mpr diff))).mpr op

end Program.BackstopRegisterInput
