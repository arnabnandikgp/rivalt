import LaneEndFunding

namespace Program.LaneEndMoved
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndFrame
variable {d : Loc} {x : Raw}
open LaneEndAdvance LaneEndSerialize
open LaneEndCredit
open LaneEndMoney (Money credit)
variable {b : Ptr} {budget : Raw} {before : Money} {paid : Ledger}
open LaneEndFunding
variable (h : Funded ma pos before paid)
    (start : Input s b d budget (credited ma before) lane (drained pos))

structure Moved (s t : SvmState) (d : Loc) (ma pos : Raw) : Prop where
  margin : At t d.m 1698 ma
  position : At t d.p 157 pos
  outside : ∀ j, ¬inSpanNat d.m 1698 j → ¬inSpanNat d.p 157 j → t.mem j = s.mem j
  quiet : traceOf t = traceOf s

include h start

theorem move :
    let y := LaneEndMoney.changed before paid
    (LaneEndMoney.release before = some y ∧ ∃ post, LaneEndPrincipal.move d.m d.p s = .ok () post ∧
      Moved s post d (set ma 83 8 y.root) (emptyCash pos)) ∨
    (LaneEndMoney.release before = none ∧ LaneEndPrincipal.move d.m d.p s = .err 6009 s) := by
  have ms := h.margin
  have ps := h.position
  have ml := start.margin.size
  have pl := start.position.size
  have raw := pl
  unfold drained at raw
  have x := d.first
  have z := d.second
  have same := OwnerDual.start start.margin.image start.position.image (by omega)
  rcases LaneEndPrincipal.receipt same ml pl with ⟨yes,u,ok,out⟩|⟨no,err⟩
  · rw [totalCash h,credited,LaneEndReorder.replace _ _ (by omega)] at out
    refine .inl ⟨(admitted h).mp yes,u,ok,?_,?_,?_,out.quiet⟩
    · exact ⟨out.left,(LaneEndField.len (by omega)).trans ms⟩
    · exact ⟨out.right,(LaneEndField.len (by omega)).trans pl⟩
    · intro j a c
      apply out.frame
      · rw [LaneEndField.len (by omega),ms];exact a
      · rw [LaneEndField.len (by omega),pl];exact c
  · exact .inr ⟨(denied h).mp no,err⟩

omit h in
theorem next {v : Nat} (f : Moved s t d (set ma 83 8 v) (emptyCash pos)) :
    Input t b d budget (set ma 83 8 v) lane (emptyCash pos) := by
  have w := start.prior
  have x := d.first
  have z := d.second
  have bs := start.allocation.size
  have ls := start.book.size
  refine ⟨w,⟨⟨start.allocation.image.fits,?_⟩,bs⟩,f.margin,⟨⟨start.book.image.fits,?_⟩,ls⟩,f.position⟩
  · intro i hi
    have off : (b+UInt64.ofNat i).toNat = b.toNat+i :=
      u64_add_ofNat_toNat_noWrap (by have := d.m.toNat_lt;omega)
    rw [f.outside _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega),start.allocation.image.data]
  · intro i hi
    have off : (d.l+UInt64.ofNat i).toNat = d.l.toNat+i :=
      u64_add_ofNat_toNat_noWrap (by have := d.p.toNat_lt;omega)
    rw [f.outside _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega),start.book.image.data]

end Program.LaneEndMoved
