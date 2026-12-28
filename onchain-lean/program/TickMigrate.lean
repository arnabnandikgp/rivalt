import TickRecord

namespace Program.TickMigrate
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage TickPath TickHandoff TickRecord TickPatch

/-! Indexed migration through the record copy, before the revision
increment. The inactive branches are in TickRecord.inactive. -/
structure Post (s u : SvmState) (ctx r : Ptr) (rec : Raw) (a b : Site) (c d : Venue.Tick.Cell) : Prop where
  left : BytesAt u a.p (source a b c d).data
  right : BytesAt u b.p (final a b c d).data
  record : BytesAt u r (update rec (Venue.Tick.location b.loc d.generation)).data
  member : BytesAt u (ctx+328) (Venue.Tick.location b.loc d.generation)
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → outside a.p a.loc.offset j →
    outside b.p b.loc.offset j → ¬ inSpanNat (ctx+328+19) 8 j →
    ¬ inSpanNat r 124 j → u.mem j = s.mem j
  level : u.stackSp.toNat+448 = s.stackSp.toNat
  trace : OwnerEvents.traceOf u = OwnerEvents.traceOf s

variable {s t u : SvmState} {ctx r layout cap : Ptr} {rec : Raw} {a b : Site} {c d : Venue.Tick.Cell}

theorem written (h : TickDispatch.Input s ctx layout cap a b) (z : Live s ctx r rec a b)
    (post : TickTransit.Post s t a b (ctx+328) c d) :
    ∃ u, TickDispatch.copy ctx r t = .ok () u ∧ Post s u ctx r rec a b c d := by
  obtain ⟨data,bytes⟩ := ready h z post
  have len := widthLocation b.loc d.generation
  obtain ⟨u,op,out,level⟩ := copy data bytes len
  have sz := size data.size len
  have beforeA := z.beforeA
  have beforeB := z.beforeB
  have sep := data.sep
  have keep (j : Ptr) (no : ¬ inSpanNat r 124 j) : u.mem j = t.mem j :=
    out.frame j (by rw [sz];exact no)
  exact ⟨u,op,⟨FundEvent.move post.left (fun j ge _ => keep j (by unfold inSpanNat;omega)),
    FundEvent.move post.right (fun j ge _ => keep j (by unfold inSpanNat;omega)),out.data,
    FundEvent.move bytes (fun j _ lt => keep j (by unfold inSpanNat;omega)),
    fun j ge aOut bOut mOut no => (keep j no).trans (post.keep j ge aOut bOut mOut),
    by rw [level,post.level],out.quiet.trans post.trace⟩⟩

theorem decision (h : TickDispatch.Input s ctx layout cap a b) (z : Live s ctx r rec a b) :
    (∃ u, Tick.migrate ctx layout r s = .ok () u) ↔
    ∃ c d, TickTransit.accepts a b (s.readU64 (ctx+240+19)).toNat cap c d := by
  rw [← TickTransit.decision h.pair]
  constructor
  · rintro ⟨u,op⟩
    obtain ⟨t,run,_⟩ := (TickDispatch.indexed h).mp op
    exact ⟨t,run⟩
  · rintro ⟨t,run⟩
    obtain ⟨_,_,_,result⟩ := TickTransit.receipt h.pair run
    obtain ⟨u,op,_⟩ := written h z result
    exact ⟨u,(TickDispatch.indexed h).mpr ⟨t,run,op⟩⟩

theorem receipt (h : TickDispatch.Input s ctx layout cap a b) (z : Live s ctx r rec a b)
    (op : Tick.migrate ctx layout r s = .ok () u) :
    ∃ c d, TickTransit.accepts a b (s.readU64 (ctx+240+19)).toNat cap c d ∧
      Post s u ctx r rec a b c d := by
  obtain ⟨t,run,cp⟩ := (TickDispatch.indexed h).mp op
  obtain ⟨c,d,yes,result⟩ := TickTransit.receipt h.pair run
  obtain ⟨v,ok,out⟩ := written h z result
  have eq := (SvmStep.ok.inj (cp.symm.trans ok)).2
  exact ⟨c,d,yes,eq.symm ▸ out⟩

end Program.TickMigrate
