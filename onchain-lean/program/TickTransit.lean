import TickHandoff

namespace Program.TickTransit
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage TickCell TickPatch TickPath TickHandoff

/-! The two writes in sequence use 448 bytes of scratch. A distinct
source page survives the arrival. On a shared page both views name the
same final bytes. -/
def accepts (a b : Site) (g : Nat) (cap : Ptr) (c d : Venue.Tick.Cell) :=
  TickDeparture.accepts a.raw a.loc.offset a.x g c ∧
  TickArrival.accepts (middle a b c) b.loc.offset b.x cap (stay a b) d

structure Post (s t : SvmState) (a b : Site) (n : Ptr) (c d : Venue.Tick.Cell) : Prop where
  left : BytesAt t a.p (source a b c d).data
  right : BytesAt t b.p (final a b c d).data
  generation : (t.readU64 (n+19)).toNat = d.generation
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → outside a.p a.loc.offset j →
    outside b.p b.loc.offset j → ¬ inSpanNat (n+19) 8 j → t.mem j = s.mem j
  level : t.stackSp.toNat+448 = s.stackSp.toNat
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf s

def run (a b : Site) (m n cap : Ptr) : SolanaM Unit := do
  Tick.depart a.p m
  Tick.arrive b.p n cap (stay a b)

variable {s t u : SvmState} {a b : Site} {m n cap : Ptr} {c d : Venue.Tick.Cell}

theorem joined (h : Pair s a b m n) (first : TickDeparture.Post s t a.p a.loc a.raw c)
    (last : TickArrival.Post t u b.p n b.loc (middle a b c) d) : Post s u a b n c d := by
  have sp := first.level
  have endAt := last.level
  refine ⟨?_,last.data,last.generation,?_,by omega,last.trace.trans first.trace⟩
  · unfold source
    split
    · next eq => rw [eq];exact last.data
    · next ne =>
      have split := h.pages.separated ne
      have size := (TickRevisit.sizes h.old.size h.old.off c).2.2
      have lay := TickCounter.layout h.dest.data h.dest.size h.dest.off
      have lo := h.old.lo
      have hi := h.old.sep
      have sep := h.sep
      have addr : (n+19).toNat = n.toNat+19 := TickMemberFrame.upper n
        (by have := h.dest.sep;have := lay.endAt;omega) 19 (by decide)
      unfold apart at split
      exact FundEvent.move first.data (fun j ge lt =>
        last.keep j (by omega) (outsidePage lay (by unfold inSpanNat;omega)) (by unfold inSpanNat;omega))
  · intro j ge left right word
    exact (last.keep j (by omega) right word).trans (first.keep j ge left)

theorem receipt (h : Pair s a b m n) (op : run a b m n cap s = .ok () u) :
    ∃ c d, accepts a b (s.readU64 (m+19)).toNat cap c d ∧ Post s u a b n c d := by
  obtain ⟨⟨⟩,t,leave,enter⟩ := (bind_ok_iff ..).mp op
  obtain ⟨c,yes,first⟩ := TickDeparture.receipt h.old leave
  obtain ⟨d,ok,last⟩ := TickArrival.receipt (loc := b.loc) (target h first) (positive h yes) enter
  exact ⟨c,d,⟨yes,ok⟩,joined h first last⟩

theorem decision (h : Pair s a b m n) :
    (∃ u, run a b m n cap s = .ok () u) ↔
      ∃ c d, accepts a b (s.readU64 (m+19)).toNat cap c d := by
  constructor
  · rintro ⟨u,op⟩
    obtain ⟨c,d,ok,_⟩ := receipt h op
    exact ⟨c,d,ok⟩
  · rintro ⟨c,d,yes,ok⟩
    obtain ⟨t,leave⟩ := (TickDeparture.decision h.old).mpr ⟨c,yes⟩
    obtain ⟨z,yes',first⟩ := TickDeparture.receipt h.old leave
    have eq := Option.some.inj (yes'.2.2.1.symm.trans yes.2.2.1)
    subst z
    obtain ⟨u,enter⟩ := (TickArrival.decision (target h first) (positive h yes)).mpr ⟨d,ok⟩
    exact ⟨u,(bind_ok_iff ..).mpr ⟨(),t,leave,enter⟩⟩

end Program.TickTransit
