import StartHeader
import BankSpan

namespace Program.StartInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open StartRule (header distinct)
open BankTable (descriptor record)
open BankSlot (Slot)
open OwnerPair (program)
variable {s t : SvmState} {p : Ptr} {a b d sys : Row} {rt : StartRule.Runtime} {rows : List Row}
    {len h : Ptr} {xs : List SerializedAccSpec} {count : Ptr} {rest : List Row} {i : Nat}

structure Input (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : StartRule.Runtime) (rows : List Row) : Prop where
  bank : BankObserved.Input s p xs len
  count : rows.length = xs.length
  receiver : BankWire.program s p xs len = rt.env.program
  canonical : BankAlias.Canonical xs (OrderInput.name rows)
  original : ∀ i, i < xs.length → (descriptor xs i).isDup = false →
    rows[i]? = some ⟨record s p xs i,(descriptor xs i).lamports⟩

abbrev First (xs : List SerializedAccSpec) :=
  (descriptor xs 0).isDup = false ∧ (descriptor xs 1).isDup = false ∧
  (descriptor xs 2).isDup = false ∧ (descriptor xs 3).isDup = false

variable (q : Input s p len xs rt (a::b::d::sys::rest))
include q

theorem many : 4 ≤ xs.length := by
  have sz := q.count
  simp only [List.length_cons] at sz
  omega

theorem first : (descriptor xs 0).isDup = false := by
  have sz := many q
  rw [Bool.eq_false_iff,ne_eq,q.canonical.repeated 0 (by omega)]
  rintro ⟨i,lt,_⟩
  omega

theorem separate : First xs ↔ distinct a b d sys := by
  have sz := many q
  rw [First,and_iff_right (first q),Bool.eq_false_iff,ne_eq,Bool.eq_false_iff,ne_eq,Bool.eq_false_iff,ne_eq,
    q.canonical.repeated 1 (by omega),q.canonical.repeated 2 (by omega),q.canonical.repeated 3 (by omega)]
  simp only [distinct,List.nodup_cons,List.mem_cons,List.not_mem_nil,or_false,not_false_eq_true,List.nodup_nil,and_true]
  constructor
  · rintro ⟨n1,n2,n3⟩
    exact ⟨fun h => h.elim (fun e => n1 ⟨0,by decide,e⟩)
        (fun h => h.elim (fun e => n2 ⟨0,by decide,e⟩) (fun e => n3 ⟨0,by decide,e⟩)),
      fun h => h.elim (fun e => n2 ⟨1,by decide,e⟩) (fun e => n3 ⟨1,by decide,e⟩),
      fun e => n3 ⟨2,by decide,e⟩⟩
  · rintro ⟨n0,n1,n2⟩
    refine ⟨?_,?_,?_⟩
    · rintro ⟨i,lt,eq⟩
      have : i = 0 := by omega
      subst i;exact n0 (.inl eq)
    · rintro ⟨i,lt,eq⟩
      rcases show i = 0 ∨ i = 1 by omega with rfl|rfl
      · exact n0 (.inr (.inl eq))
      · exact n1 (.inl eq)
    · rintro ⟨i,lt,eq⟩
      rcases show i = 0 ∨ i = 1 ∨ i = 2 by omega with rfl|rfl|rfl
      · exact n0 (.inr (.inr eq))
      · exact n1 (.inr eq)
      · exact n2 eq

theorem unique (op : OrderStart.headers (accPtr p xs 0) (accPtr p xs 1)
    (accPtr p xs 2) (accPtr p xs 3) (program p xs len) s = .ok () t) : distinct a b d sys := by
  have sz := many q
  obtain ⟨ma,dst,sy,_⟩ := StartHeader.markers op
  exact (separate q).mp ⟨first q,
    BankDescriptor.original q.bank (by omega) (BankObserved.initial s) ma,
    BankDescriptor.original q.bank (by omega) (BankObserved.initial s) dst,
    BankDescriptor.original q.bank (by omega) (BankObserved.initial s) sy⟩

theorem slot {r : Row} (idx : i < xs.length) (orig : (descriptor xs i).isDup = false)
    (eq : (a::b::d::sys::rest)[i]? = some r) :
    Slot s (accPtr p xs i) r.raw r.funds ∧ r.raw.data.length = (descriptor xs i).dataLen.toNat := by
  have e := Option.some.inj (eq.symm.trans (q.original i idx orig))
  rw [e]
  exact ⟨(BankSlot.setup q.bank.wire q.bank.low (BankTable.member idx) orig).1,BankTable.size⟩

theorem slots (different : distinct a b d sys) :
    StartHeader.Slots s (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
      (program p xs len) rt a b d sys := by
  have sz := many q
  obtain ⟨p0,p1,p2,p3⟩ := (separate q).mpr different
  have ma := slot q (r := b) (by omega) p1 rfl
  have dst := slot q (r := d) (by omega) p2 rfl
  exact ⟨(slot q (by omega) p0 rfl).1,ma.1,dst.1,(slot q (by omega) p3 rfl).1,
    by rw [← q.receiver];exact (BankLayout.instruction q.bank.wire q.bank.low).2.2,
    q.bank.low,by rw [ma.2];exact UInt64.toNat_lt _,by rw [dst.2];exact UInt64.toNat_lt _⟩

theorem check :
    OrderStart.headers (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
      (program p xs len) s = .ok () t ↔ distinct a b d sys ∧ header rt a b ∧ t = s := by
  constructor
  · intro op
    have diff := unique q op
    exact ⟨diff,(StartHeader.checked (slots q diff)).mp op⟩
  · rintro ⟨diff,h⟩
    exact (StartHeader.checked (slots q diff)).mpr h

end Program.StartInput
