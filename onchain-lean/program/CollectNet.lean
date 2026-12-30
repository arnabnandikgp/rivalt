import CollectPending

namespace Program.CollectNet
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectAmounts CollectStores CollectCredits CollectPending

/-! Reconcile the temporary funding word and total. Neither of
the two additions can overwrite a live slot or an earlier row. -/
structure Stage (t : SvmState) (slot r p : Ptr) (x : Row) : Prop where
  top : p.toNat + 32 ≤ r.toNat
  next : r.toNat + 64 ≤ slot.toNat
  endPos : slot.toNat + 76 ≤ 2^64
  admitted : Admitted x
  trade : FundSigned.signed (value t (slot+44)) = x.leg.trading
  fund : value t (p+16) = pack (pending x)

variable {s t u : SvmState} {p r slot a n : Ptr} {neg : Bool} {x : Row}

theorem stage (h : Inputs s slot a r n neg x) (e : Stored s t r (pack (x.leg.q*x.index)))
    (level : p.toNat+32 = s.stackSp.toNat)
    (f : Stored {t with stackSp := p} u (p+16) (pack (pending x))) :
    Stage u slot r p x := by
  have top := h.space.above
  have next := h.space.next
  have finish := h.space.endPos
  have trade := (loaded h e).2.2
  have addr : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have tr : (slot+44).toNat = slot.toNat+44 := u64_add_ofNat_toNat_noWrap (k := 44) (by omega)
  refine ⟨by omega,next,finish,h.admitted,?_,f.eq⟩
  rw [f.other (by unfold Fits;omega : Fits (slot+44)) (.inl (by omega))]
  exact trade

theorem gate (h : Stage s slot r p x) (t : SvmState) :
    Collect.coefficient (p+16) s = .ok () t ↔
      within (pending x) coefficientLimit = true ∧ t = s := by
  rw [CollectCoefficient.check,require_ok_iff,h.fund,FundSigned.representable _
    (limits h.admitted).2.1]

theorem total (h : Stage s slot r p x) :
    ∃ t, Wide.add p (slot+44) (p+16) s = .ok () t ∧
      Values t slot r p x ∧ Stored s t p (pack (net x)) := by
  obtain ⟨low,next,finish,adm,trade,fund⟩ := h
  have addr : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have tr : (slot+44).toNat = slot.toNat+44 := u64_add_ofNat_toNat_noWrap (k := 44) (by omega)
  have dest := layout (r := r) (by omega)
  have fp : Fits p := by unfold Fits;omega
  have ff : Fits (p+16) := by unfold Fits;omega
  have ft : Fits (slot+44) := by unfold Fits;omega
  obtain ⟨t,ok,out⟩ := WideOperation.add s fp (slot+44) (p+16)
  rw [packed _ _ trade,fund,FundSigned.sum] at out
  refine ⟨t,ok,⟨adm,dest,⟨fp,dest.before (by omega)⟩,⟨ff,dest.before (by omega)⟩,
    ⟨ft,dest.below (by omega)⟩,out.eq,?_,?_⟩,out⟩
  · rw [out.other ff (.inl (by omega)),fund]
  · rw [out.other ft (.inl (by omega)),trade]

structure Output (s z : SvmState) (r : Ptr) (x : Row) : Prop where
  checkpoint : value z r = pack (settled x).checkpoint
  trade : value z (r+16) = pack (settled x).trading
  funding : value z (r+32) = pack (settled x).funding
  debt : value z (r+48) = pack (due x)
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → ¬inSpanNat r 64 j → z.mem j = s.mem j
  level : z.stackSp.toNat+32 = s.stackSp.toNat
  trace : OwnerEvents.traceOf z = OwnerEvents.traceOf s

theorem output {v z : SvmState} (sp : Space s slot r)
    (e : Stored s t r (pack (x.leg.q*x.index))) (level : p.toNat+32 = s.stackSp.toNat)
    (f : Stored {t with stackSp := p} u (p+16) (pack (pending x)))
    (sum : Stored u v p (pack (net x))) (rec : Record v z r x) :
    Output s z r x := by
  have top := sp.above
  have next := sp.next
  have finish := sp.endPos
  have addr : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have keep := (stored f (by omega : (p+16).toNat+16 ≤ s.stackSp.toNat)).thenTail
    (stored sum (by omega))
  have before (j : Ptr) (hi : s.stackSp.toNat ≤ j.toNat)
      (outside : j.toNat < r.toNat+16 ∨ r.toNat+64 ≤ j.toNat) :
      z.mem j = t.mem j := (rec.keep j outside).trans (keep.keep j hi)
  refine ⟨?_,rec.trade,rec.funding,rec.debt,?_,?_,rec.trace.trans (keep.quiet.trans e.quiet)⟩
  · rw [unchanged (s := t) (by unfold Fits;omega : Fits r)
      (fun j lo hi => before j (by omega) (.inl hi)),e.eq]
    rfl
  · intro j hi outside
    unfold inSpanNat at outside
    exact (before j hi (by omega)).trans (e.keep j (by unfold Outside inSpanNat;omega))
  · rw [rec.level,keep.level]
    exact level

end Program.CollectNet
