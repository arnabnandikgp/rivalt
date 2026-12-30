import PackedHeader

namespace Program.PackedInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedPlan (header distinct)
open BankTable (descriptor)
open OwnerPair (program)
open StartInput (Input slot)
open PackedHeader (Slots)
variable {s t : SvmState} {p : Ptr} {a b c d sys : Row} {rt : StartRule.Runtime}
    {xs : List SerializedAccSpec} {len : Ptr} {r : Ptr} {j : Nat} {rest : List Row} {h : Ptr}

abbrev First (xs : List SerializedAccSpec) :=
  StartInput.First xs ∧ (descriptor xs 4).isDup = false

theorem many (q : Input s p len xs rt (a::b::c::d::sys::rest)) : 5 ≤ xs.length := by
  have sz := q.count
  simp only [List.length_cons] at sz
  omega

variable (q : Input s p len xs rt (a::b::c::d::sys::rest))
include q

theorem separate : First xs ↔ distinct a b c d sys := by
  have sz := many q
  rw [First,StartInput.separate q,Bool.eq_false_iff,ne_eq,q.canonical.repeated 4 (by omega)]
  have last : (∃ j, j < 4 ∧ OrderInput.name (a::b::c::d::sys::rest) j =
        OrderInput.name (a::b::c::d::sys::rest) 4) ↔
      a.raw.account.key = sys.raw.account.key ∨ b.raw.account.key = sys.raw.account.key ∨
      c.raw.account.key = sys.raw.account.key ∨ d.raw.account.key = sys.raw.account.key := by
    constructor
    · rintro ⟨j,lt,eq⟩
      rcases show j = 0 ∨ j = 1 ∨ j = 2 ∨ j = 3 by omega with rfl|rfl|rfl|rfl
      · exact .inl eq
      · exact .inr (.inl eq)
      · exact .inr (.inr (.inl eq))
      · exact .inr (.inr (.inr eq))
    · rintro (eq|eq|eq|eq)
      · exact ⟨0,by decide,eq⟩
      · exact ⟨1,by decide,eq⟩
      · exact ⟨2,by decide,eq⟩
      · exact ⟨3,by decide,eq⟩
  rw [last]
  simp only [StartRule.distinct,distinct,List.nodup_cons,List.mem_cons,List.not_mem_nil,or_false,
    not_false_eq_true,List.nodup_nil,and_true]
  grind

theorem unique (op : PackedStart.headers (accPtr p xs 0) (accPtr p xs 1)
    (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 4) (program p xs len) s = .ok () t) :
    distinct a b c d sys := by
  have sz := many q
  obtain ⟨ma,ip,dst,sy,_⟩ := PackedHeader.markers op
  exact (separate q).mp ⟨⟨StartInput.first q,
    BankDescriptor.original q.bank (by omega) (BankObserved.initial s) ma,
    BankDescriptor.original q.bank (by omega) (BankObserved.initial s) ip,
    BankDescriptor.original q.bank (by omega) (BankObserved.initial s) dst⟩,
    BankDescriptor.original q.bank (by omega) (BankObserved.initial s) sy⟩

theorem slots (different : distinct a b c d sys) :
    Slots s (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 4)
      (program p xs len) rt a b c d sys := by
  have sz := many q
  obtain ⟨⟨p0,p1,p2,p3⟩,p4⟩ := (separate q).mpr different
  have ma := slot q (r := b) (by omega) p1 rfl
  have ip := slot q (r := c) (by omega) p2 rfl
  have dst := slot q (r := d) (by omega) p3 rfl
  exact ⟨⟨(slot q (by omega) p0 rfl).1,ma.1,dst.1,(slot q (by omega) p4 rfl).1,
    by rw [← q.receiver];exact (BankLayout.instruction q.bank.wire q.bank.low).2.2,
    q.bank.low,by rw [ma.2];exact UInt64.toNat_lt _,by rw [dst.2];exact UInt64.toNat_lt _⟩,
    ip.1,by rw [ip.2];exact UInt64.toNat_lt _⟩

theorem check :
    PackedStart.headers (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
      (accPtr p xs 4) (program p xs len) s = .ok () t ↔ distinct a b c d sys ∧ header rt a b c ∧ t = s := by
  constructor
  · intro op
    have diff := unique q op
    exact ⟨diff,(PackedHeader.checked (slots q diff)).mp op⟩
  · rintro ⟨diff,h⟩
    exact (PackedHeader.checked (slots q diff)).mpr h

end Program.PackedInput
