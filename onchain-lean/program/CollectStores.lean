import CollectAmounts

namespace Program.CollectStores
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectAmounts

/-! The settlement branch writes exactly three wide cells in the
scratch row. The checkpoint at offset zero survives every branch. -/
structure Record (s t : SvmState) (r : Ptr) (x : Row) : Prop where
  trade : value t (r+16) = pack (settled x).trading
  funding : value t (r+32) = pack (settled x).funding
  debt : value t (r+48) = pack (due x)
  keep : ∀ j : Ptr, j.toNat < r.toNat+16 ∨ r.toNat+64 ≤ j.toNat → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf s

structure Layout (r : Ptr) : Prop where
  endPos : r.toNat+64 ≤ 2^64
  a : (r+16).toNat = r.toNat+16
  b : (r+32).toNat = r.toNat+32
  c : (r+48).toNat = r.toNat+48

variable {s t u v : SvmState} {r p : Ptr} {x : Row}

theorem layout (endPos : r.toNat+64 ≤ 2^64) : Layout r :=
  ⟨endPos,u64_add_ofNat_toNat_noWrap (k := 16) (by omega),
    u64_add_ofNat_toNat_noWrap (k := 32) (by omega),u64_add_ofNat_toNat_noWrap (k := 48) (by omega)⟩

theorem Layout.fits (h : Layout r) : Fits (r+16) ∧ Fits (r+32) ∧ Fits (r+48) := by
  obtain ⟨_,_,_,_⟩ := h
  unfold Fits
  omega

theorem Layout.below (h : Layout r) (above : r.toNat+64 ≤ p.toNat) :
    Apart (r+16) p ∧ Apart (r+32) p ∧ Apart (r+48) p := by
  obtain ⟨_,_,_,_⟩ := h
  unfold Apart
  omega

theorem Layout.before (h : Layout r) (low : p.toNat+16 ≤ r.toNat) :
    Apart (r+16) p ∧ Apart (r+32) p ∧ Apart (r+48) p := by
  obtain ⟨_,_,_,_⟩ := h
  unfold Apart
  omega

theorem debtLast (h : Layout r)
    (a : Stored s t (r+16) (pack (settled x).trading))
    (b : Stored t u (r+32) (pack (settled x).funding))
    (c : Stored u v (r+48) (pack (due x))) : Record s v r x := by
  obtain ⟨fa,fb,_⟩ := h.fits
  obtain ⟨_,_,_,_⟩ := h
  refine ⟨?_,?_,c.eq,?_,c.level.trans (b.level.trans a.level),c.quiet.trans (b.quiet.trans a.quiet)⟩
  · rw [c.other fa (.inr (by omega)),b.other fa (.inr (by omega)),a.eq]
  · rw [c.other fb (.inr (by omega)),b.eq]
  · intro j hj
    rw [c.keep,b.keep,a.keep] <;> unfold Outside inSpanNat <;> omega

theorem debtFirst (h : Layout r)
    (c : Stored s t (r+48) (pack (due x)))
    (a : Stored t u (r+16) (pack (settled x).trading))
    (b : Stored u v (r+32) (pack (settled x).funding)) : Record s v r x := by
  obtain ⟨fa,_,fc⟩ := h.fits
  obtain ⟨_,_,_,_⟩ := h
  refine ⟨?_,b.eq,?_,?_,b.level.trans (a.level.trans c.level),b.quiet.trans (a.quiet.trans c.quiet)⟩
  · rw [b.other fa (.inr (by omega)),a.eq]
  · rw [b.other fc (.inl (by omega)),a.other fc (.inl (by omega)),c.eq]
  · intro j hj
    rw [b.keep,a.keep,c.keep] <;> unfold Outside inSpanNat <;> omega

end Program.CollectStores
