import OrderPair

namespace Program.OrderInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Env Row seeds Header)
open BankTable (record descriptor)
variable {s : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {a b : Row} {e : Env}

def name (rows : List Row) (i : Nat) : Key :=
  (rows[i]?.map (·.raw.account.key)).getD 0

/-- An original slot supplies its exact wire image. Repeated slots are
identified by key alone. No duplicate stub is treated as a full record. -/
structure Input (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Env) (rows : List Row) : Prop where
  bank : BankObserved.Input s p xs len
  count : rows.length = xs.length
  receiver : BankWire.program s p xs len = e.program
  canonical : BankAlias.Canonical xs (name rows)
  original : ∀ i, i < xs.length → (descriptor xs i).isDup = false →
    rows[i]? = some ⟨record s p xs i,(descriptor xs i).lamports⟩
  service : ∀ a b rest, rows = a::b::rest → a.raw.account.key ≠ b.raw.account.key → Header e a b →
    OrderAddress.result s (accPtr p xs 1) (OwnerPair.program p xs len) = e.derive (seeds b.raw)

variable {rest : List Row} (q : Input s p len xs e (a::b::rest))
include q

theorem first : (descriptor xs 0).isDup = false := by
  have sz := q.count
  simp only [List.length_cons] at sz
  exact Bool.eq_false_iff.mpr (fun dup => by
    obtain ⟨j,lt,_⟩ := (q.canonical.repeated 0 (by omega)).mp dup
    omega)

theorem second :
    (descriptor xs 1).isDup = false ↔ a.raw.account.key ≠ b.raw.account.key := by
  have sz := q.count
  simp only [List.length_cons] at sz
  rw [Bool.eq_false_iff,ne_eq,q.canonical.repeated 1 (by omega)]
  constructor
  · exact fun no eq => no ⟨0,by decide,eq⟩
  · rintro ne ⟨i,lt,eq⟩
    have : i = 0 := by omega
    subst i
    exact ne eq

theorem setup (diff : a.raw.account.key ≠ b.raw.account.key) :
    OrderPair.Setup s (accPtr p xs 0) (accPtr p xs 1) (OwnerPair.program p xs len) a b e := by
  have sz := q.count
  simp only [List.length_cons] at sz
  have p0 : 0 < xs.length := by omega
  have p1 : 1 < xs.length := by omega
  have one := first q
  have two := (second q).mpr diff
  have payer : a = ⟨record s p xs 0,(descriptor xs 0).lamports⟩ := Option.some.inj (q.original 0 p0 one)
  have page : b = ⟨record s p xs 1,(descriptor xs 1).lamports⟩ := Option.some.inj (q.original 1 p1 two)
  have wire := q.bank.wire
  obtain ⟨_,base,gap,_⟩ := BankLayout.slot wire (BankTable.member p0) one
  simp only [Nat.zero_add] at gap
  obtain ⟨slot,_,_,_,limit⟩ := BankLayout.slot wire (BankTable.member p1) two
  rw [ValidAccSlot,ite_eq_right (by simp [two])] at slot
  refine ⟨?_,?_,?_,?_,q.bank.low,Nat.le_trans (by decide) q.bank.room,
    Nat.le_trans q.bank.low base,by omega,?_,q.service _ _ _ rfl diff⟩
  · rw [payer]
    exact (BankSlot.setup wire q.bank.low (BankTable.member p0) one).1
  · rw [page]
    exact (BankSlot.setup wire q.bank.low (BankTable.member p1) two).1
  · rw [← q.receiver]
    exact (BankLayout.instruction wire q.bank.low).2.2
  · rw [page]
    exact ⟨(descriptor xs 1).dataLen,slot.2.2.2.2.2.2.2.1,BankTable.size.symm⟩
  · rw [page]
    change (accPtr p xs 1).toNat + 88 + (record s p xs 1).data.length < _
    rw [BankTable.size];exact limit

end Program.OrderInput
