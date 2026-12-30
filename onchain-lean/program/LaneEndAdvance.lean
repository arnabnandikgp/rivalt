import LaneEndProgress

namespace Program.LaneEndAdvance
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndFrame
variable {d : Loc} {x : Raw}
open LaneEndProgress
variable {b : Ptr} {budget : Raw}

structure Input (s : SvmState) (b : Ptr) (d : Loc) (budget ma lane pos : Raw) : Prop where
  prior : b.toNat+76 ≤ d.m.toNat
  allocation : At s b 76 budget
  margin : At s d.m 1698 ma
  book : At s d.l 191 lane
  position : At s d.p 157 pos

structure Effect (s t : SvmState) (b : Ptr) (d : Loc) (budget ma lane pos : Raw) : Prop where
  allocation : BytesAt t b budget.data
  margin : At t d.m 1698 ma
  book : At t d.l 191 lane
  position : At t d.p 157 pos
  outside : ∀ j, ¬inSpanNat b 76 j → ¬inSpanNat d.m 1698 j → ¬inSpanNat d.l 191 j →
    ¬inSpanNat d.p 157 j → t.mem j = s.mem j
  quiet : traceOf t = traceOf s

theorem rearrange (b : Ptr) (d : Loc) (k : Bool) :
    LaneEnd.advance b d.m d.l d.p k =
      (LaneEndSteps.budget b d.l >>= fun _ => stage d k) := by
  rw [LaneEndSteps.advance]
  cases k <;> rfl

theorem host (prior seq : Nat) (ledger : LaneEndCredit.Ledger) (k : Bool) :
    LaneEndRule.room (initial budget ma lane pos prior seq ledger) k = true ↔
      LaneEndCapacity.room budget lane ∧ allowed ma lane pos k := by
  simp only [LaneEndRule.room,initial,Bool.and_eq_true,Bool.or_eq_true,
    bne_iff_ne,LaneEndCapacity.room,allowed,LaneEndChoice.allowed,LaneEndChoice.children,
    LaneEndCounter.fits,LaneEndRevision.allowed]
  grind

variable (h : Input s b d budget ma lane pos)
include h

theorem start (out : StoreImage.Updated s t b (LaneEndCapacity.record budget lane).data) :
    Frame t t d ma lane pos ∧ (LaneEndCapacity.record budget lane).data.length = 76 := by
  have a := h.prior
  have u := d.first
  have v := d.second
  have size := h.allocation.size
  have first := LaneEndField.len (a:=budget) (i:=60) (n:=8) (v:=LaneEndCapacity.used budget lane)
    (by omega)
  have len : (LaneEndCapacity.record budget lane).data.length = 76 :=
    (LaneEndField.len (by rw [first];omega)).trans (first.trans size)
  exact ⟨⟨preserve h.margin out len (.inr a),preserve h.book out len (.inr (by omega)),
    preserve h.position out len (.inr (by omega)),fun _ _ _ _ => rfl,rfl⟩,len⟩

theorem commit {k : Bool}
    (out : StoreImage.Updated s t b (LaneEndCapacity.record budget lane).data)
    (f : Frame t u d (parentOut ma k) (laneOut lane k) (posOut pos k)) :
    Effect s u b d (LaneEndCapacity.record budget lane) (parentOut ma k) (laneOut lane k) (posOut pos k) := by
  have len := (start h out).2
  have a := h.prior
  have y := d.first
  have z := d.second
  refine ⟨⟨out.data.fits,?_⟩,f.margin,f.book,f.position,?_,f.quiet.trans out.quiet⟩
  · intro i hi
    have off : (b+UInt64.ofNat i).toNat = b.toNat+i := u64_add_ofNat_toNat_noWrap (by
      have := d.p.toNat_lt;omega)
    rw [f.outside _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
      (by unfold inSpanNat;omega),out.data.data]
  · intro j nb nm nl np
    exact (f.outside j nm nl np).trans (out.frame j (by rw [len];exact nb))

theorem receipt (k : Bool) (prior seq : Nat) (ledger : LaneEndCredit.Ledger) :
    let initialState := initial budget ma lane pos prior seq ledger
    (LaneEndRule.room initialState k = true ∧ ∃ post,
      LaneEnd.advance b d.m d.l d.p k s = .ok () post ∧
      Effect s post b d (LaneEndCapacity.record budget lane)
        (parentOut ma k) (laneOut lane k) (posOut pos k)) ∨
    (LaneEndRule.room initialState k ≠ true ∧ ∃ post,
      LaneEnd.advance b d.m d.l d.p k s = .err 6010 post ∧ traceOf post = traceOf s ∧
        OwnerReceipt.visible s (.err 6010 post) = s) := by
  intro init
  have eq : LaneEndRule.room init k = true ↔
      LaneEndCapacity.room budget lane ∧ allowed ma lane pos k := host prior seq ledger k
  rw [rearrange]
  rcases LaneEndCapacity.receipt h.allocation.image h.allocation.size h.book.image h.book.size with
    ⟨valid,v,ok,out⟩|⟨bad,err⟩
  · rcases LaneEndProgress.receipt (start h out).1 k with
      ⟨yes,w,good,f⟩|⟨no,w,err,silent⟩
    · exact .inl ⟨eq.mpr ⟨valid,yes⟩,w,(MakerClock.bind ok _).trans good,commit h out f⟩
    · exact .inr ⟨fun good => no (eq.mp good).2,w,(MakerClock.bind ok _).trans err,
        silent.trans out.quiet,rfl⟩
  · exact .inr ⟨fun good => bad (eq.mp good).1,s,LaneEndCounter.fail err _,rfl,rfl⟩

end Program.LaneEndAdvance
