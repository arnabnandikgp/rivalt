import TickDirectory

namespace Program.TickAdmission
open LeanSVM Venue CashWire TickCell TickPath TickInspect

/-! The host omits two intermediate checks. The pre-state hypothesis
for the aggregate limit is separate from the member decomposition
which justifies backing after removing a member who stays. -/
variable {a b : Site} {g : Nat} {cap : Ptr} {c d : Venue.Tick.Cell}

theorem acceptsInsert {raw : Raw} {i : Nat} {x : Venue.Tick.Member} {keep : Bool}
    (occ : occupied raw i) (funded : Venue.Tick.backed (entry raw i) = true)
    (lim : Venue.Tick.envelope (entry raw i) = true) :
    TickArrival.accepts raw i x cap keep d ↔
      Venue.Tick.insert (entry raw i) x cap.toNat keep = some d := by
  refine ⟨fun ok => ok.2.2,fun ok => ⟨occ,⟨?_,?_,funded,lim⟩,ok⟩⟩
  · simp [Venue.Tick.insert,guard,Option.bind_eq_some_iff] at ok
    exact ok.1.1
  · simp [Venue.Tick.insert,guard,Option.bind_eq_some_iff] at ok
    intro ne
    have sign := ok.1.2.2.2.2 ne
    rw [← Int.sign_eq_neg_one_iff_neg,sign,Int.sign_eq_neg_one_iff_neg]

theorem acceptsRemoval (occ : occupied a.raw a.loc.offset)
    (v : valid (entry a.raw a.loc.offset) a.x.q)
    (funds : ∃ xs, TickRemainder.Funds (entry a.raw a.loc.offset) (a.x::xs)) :
    TickDeparture.accepts a.raw a.loc.offset a.x g c ↔
      Venue.Tick.remove (entry a.raw a.loc.offset) a.x g = some c := by
  refine ⟨fun ok => ok.2.2.1,fun ok => ⟨occ,v,ok,?_⟩⟩
  obtain ⟨xs,totals⟩ := funds
  have backed := (TickRemainder.remainder v.2.2.1 totals).2
  simp [Venue.Tick.remove,guard,Option.bind_eq_some_iff] at ok
  rw [← ok.2.2]
  exact backed

theorem same (pages : Pages a b) (size : a.raw.data.length = 4393) (off : a.loc.offset < 64)
    (eq : a.loc = b.loc) (ok : TickDeparture.accepts a.raw a.loc.offset a.x g c) :
    TickArrival.accepts (middle a b c) b.loc.offset b.x cap (stay a b) d ↔
      Venue.Tick.insert c b.x cap.toNat true = some d := by
  obtain ⟨entryEq,occ,_,_⟩ := stayed pages size off eq ok
  have lim : Venue.Tick.envelope c = true := by
    have rem := ok.2.2.1
    simp [Venue.Tick.remove,guard,Option.bind_eq_some_iff] at rem
    rw [← rem.2.2]
    exact rem.2.1.2.2
  have good := ok.2.2.2
  rw [acceptsInsert occ (by rw [entryEq];exact good) (by rw [entryEq];exact lim),entryEq,stay,
    decide_eq_true eq]

theorem different (pages : Pages a b) (size : a.raw.data.length = 4393)
    (x : a.loc.offset < 64) (y : b.loc.offset < 64) (ne : a.loc ≠ b.loc)
    (lim : Venue.Tick.envelope (entry b.raw b.loc.offset) = true) :
    TickArrival.accepts (middle a b c) b.loc.offset b.x cap (stay a b) d ↔
      occupied b.raw b.loc.offset ∧ Venue.Tick.backed (entry b.raw b.loc.offset) = true ∧
      Venue.Tick.insert (entry b.raw b.loc.offset) b.x cap.toNat false = some d := by
  obtain ⟨entryEq,occ⟩ := moved pages size x y ne c
  rw [stay,decide_eq_false ne]
  constructor
  · intro ok
    exact ⟨occ.mp ok.1,entryEq ▸ ok.2.1.2.2.1,by rw [← entryEq];exact ok.2.2⟩
  · rintro ⟨bit,back,ins⟩
    rw [acceptsInsert (occ.mpr bit) (by rw [entryEq];exact back) (by rw [entryEq];exact lim),entryEq]
    exact ins

end Program.TickAdmission
