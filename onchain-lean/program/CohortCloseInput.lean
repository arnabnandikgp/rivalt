import CohortCloseMarkers

namespace Program.CohortCloseInput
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
open BankTable (descriptor)
open CohortCloseMarkers (Images identify markers)

theorem comparisons : distinct rows = true ↔
    BankAlias.Distinct (OrderInput.name rows) rows.length := by
  simp only [distinct,List.all_eq_true,List.mem_range,bne_iff_ne,BankAlias.Distinct]

theorem prefixKey (i : Nat) (lt : i < 23) :
    OrderInput.name (b.list tail) i = OrderInput.name (b.list []) i := by
  unfold OrderInput.name Bundle.list
  rw [List.getElem?_append_left (by exact lt), List.append_nil]

variable (h : Input s p len xs rt (b.list tail))
include h

theorem count : xs.length = 23 + tail.length := by rw [← h.count,Bundle.list,List.length_append];rfl

theorem separate : distinct (b.list []) = true ↔ ∀ i, i < 23 → (descriptor xs i).isDup = false := by
  rw [comparisons]
  have n := count h
  constructor
  · intro keys i hi
    cases dup : (descriptor xs i).isDup
    · rfl
    obtain ⟨j,lt,eq⟩ := (h.canonical.repeated i (by omega)).mp dup
    rw [prefixKey _ (by omega),prefixKey i hi] at eq
    exact (keys i hi j lt eq).elim
  · intro slots i hi j lt eq
    change i < 23 at hi
    rw [← prefixKey (tail:=tail) j (by omega),← prefixKey (tail:=tail) i hi] at eq
    have dup := (h.canonical.repeated i (by omega)).mpr ⟨j,lt,eq⟩
    rw [slots i hi] at dup
    contradiction

theorem initial (ok : identify (slots p len xs) s = .ok () t) : distinct (b.list []) = true := by
  have size := count h
  obtain ⟨v0,v1,v2,v3,v4,v5,v6,v7,v8,v9,v10,v11,v12,v13,v14,v15,v16,v17,v18,v19,v20,v21,v22⟩ := (markers.mp ok).1
  apply (separate h).mpr
  intro i lt
  apply BankDescriptor.original h.bank (by omega) (BankObserved.initial s)
  rcases (show i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 ∨ i = 9 ∨ i = 10 ∨ i = 11 ∨ i = 12 ∨ i = 13 ∨ i = 14 ∨ i = 15 ∨ i = 16 ∨ i = 17 ∨ i = 18 ∨ i = 19 ∨ i = 20 ∨ i = 21 ∨ i = 22 by omega)
    with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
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
  · exact v19
  · exact v20
  · exact v21
  · exact v22

theorem slot {i : Nat} {r : Row} (hi : i < xs.length) (orig : (descriptor xs i).isDup = false)
    (eq : (b.list tail)[i]? = some r) :
    Slot s (accPtr p xs i) r.raw r.funds ∧ r.raw.data.length = (descriptor xs i).dataLen.toNat := by
  rw [Option.some.inj (eq.symm.trans (h.original i hi orig))]
  exact ⟨(BankSlot.setup h.bank.wire h.bank.low (BankTable.member hi) orig).1,BankTable.size⟩

theorem images (diff : distinct (b.list []) = true) : Images s (slots p len xs) rt b := by
  have o := (separate h).mp diff
  have n := count h
  have account (i : Nat) (r : Row) (lt : i < 23) (eq : (b.list tail)[i]? = some r) :=
    (slot h (i:=i) (by omega) (o i lt) eq).1
  exact ⟨h.bank.low,by rw [←h.receiver];exact (BankLayout.instruction h.bank.wire h.bank.low).2.2,
    account 0 b.payer (by decide) rfl,
    account 1 b.d (by decide) rfl,
    account 2 b.m (by decide) rfl,
    account 3 b.i (by decide) rfl,
    account 4 b.mint (by decide) rfl,
    account 5 b.a (by decide) rfl,
    account 6 b.v (by decide) rfl,
    account 7 b.l (by decide) rfl,
    account 8 b.x (by decide) rfl,
    account 9 b.w (by decide) rfl,
    account 10 b.pool (by decide) rfl,
    account 11 b.j (by decide) rfl,
    account 12 b.tok (by decide) rfl,
    account 13 b.st (by decide) rfl,
    account 14 b.risk (by decide) rfl,
    account 15 b.ly (by decide) rfl,
    account 16 b.ma (by decide) rfl,
    account 17 b.ip (by decide) rfl,
    account 18 b.ex (by decide) rfl,
    account 19 b.c (by decide) rfl,
    account 20 b.r (by decide) rfl,
    account 21 b.g (by decide) rfl,
    account 22 b.sys (by decide) rfl⟩

end Program.CohortCloseInput
