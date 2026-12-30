import TickDebited

namespace Program.TickDeparture
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage TickCell
open TickPatch TickDelta TickInspect TickBody TickExit

/-! Compare the actual departure routine to the host removal including
the intermediate backing condition. Preserve every other byte above
the incoming stack. -/
def accepts (raw : Raw) (i : Nat) (x : Venue.Tick.Member) (g : Nat) (d : Venue.Tick.Cell) :=
  occupied raw i ∧ valid (entry raw i) x.q ∧ Venue.Tick.remove (entry raw i) x g = some d ∧
    Venue.Tick.backed d = true

structure Post (s t : SvmState) (a : Ptr) (loc : Venue.Tick.Location) (raw : Raw)
    (d : Venue.Tick.Cell) : Prop where
  data : BytesAt t a (Venue.Tick.writeCell raw loc d).data
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → outside a loc.offset j → t.mem j = s.mem j
  level : t.stackSp.toNat+224 = s.stackSp.toNat
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf s

variable {s t v : SvmState} {a m : Ptr} {i : Nat} {raw : Raw} {x : Venue.Tick.Member}
    {loc : Venue.Tick.Location} {d : Venue.Tick.Cell}

theorem output (h : AtCell v a m loc.offset raw x) (fr : GovernInput.Frame s v 112)
    (res : Result v t a loc.offset raw d) : Post s t a loc raw d := by
  obtain ⟨u,writes,stack,last⟩ := res.out
  have image := updated h.data h.size loc h.off writes (fun _ _ _ => rfl)
  have lo := h.lo
  have hi := h.sep
  have lev := fr.level
  have endAt := last.level
  rw [stack] at endAt
  refine ⟨FundEvent.move image (fun j ge _ => last.keep j (by rw [stack];omega)),
    ?_,by omega,last.trace.trans (writes.trace.trans fr.trace)⟩
  intro j above out
  exact (last.keep j (by rw [stack];omega)).trans ((writes.keep j out).trans (fr.keep j above))

theorem decision (h : Input s a m i raw x) :
    (∃ t, Tick.depart a m s = .ok () t) ↔
      ∃ d, accepts raw i x (s.readU64 (m+19)).toNat d := by
  obtain ⟨v,_,image,g,inspect⟩ := TickBody.start h
  rw [parts]
  constructor
  · rintro ⟨t,ok⟩
    obtain ⟨p,u,op,next⟩ := (bind_ok_iff ..).mp ok
    obtain ⟨bit,valid,hp,hu⟩ := (inspect p u).mp op
    subst p u
    obtain ⟨yes,run⟩ := (guards image t).mp next
    obtain ⟨z,_,effect⟩ := TickDebited.changed image valid bit yes
    obtain ⟨post,_⟩ := (effect t).mp run
    rw [← g]
    exact ⟨_,bit,valid,(TickDelta.reduce valid h.limits).mpr
      ⟨yes.1,yes.2.1,yes.2.2.1,yes.2.2.2,post,rfl⟩⟩
  · rintro ⟨d,bit,valid,remove⟩
    rw [← g] at remove
    obtain ⟨pos,gen,cash,whole,post,_⟩ := (TickDelta.reduce valid h.limits).mp remove
    have yes : admit (entry raw i) x (v.readU64 (m+19)).toNat := ⟨pos,gen,cash,whole⟩
    obtain ⟨t,_,effect⟩ := TickDebited.changed image valid bit yes
    exact ⟨t,(bind_ok_iff ..).mpr ⟨_,_,(inspect _ _).mpr ⟨bit,valid,rfl,rfl⟩,
      (guards image t).mpr ⟨yes,(effect t).mpr ⟨post,rfl⟩⟩⟩⟩

theorem receipt (h : Input s a m loc.offset raw x) (op : Tick.depart a m s = .ok () t) :
    ∃ d, accepts raw loc.offset x (s.readU64 (m+19)).toNat d ∧ Post s t a loc raw d := by
  obtain ⟨v,fr,image,g,inspect⟩ := TickBody.start h
  rw [parts,bind_ok_iff] at op
  obtain ⟨p,u,start,next⟩ := op
  obtain ⟨bit,valid,hp,hu⟩ := (inspect p u).mp start
  subst p u
  obtain ⟨yes,run⟩ := (guards image t).mp next
  obtain ⟨z,res,effect⟩ := TickDebited.changed image valid bit yes
  obtain ⟨post,eq⟩ := (effect t).mp run
  subst z
  rw [← g]
  exact ⟨_,⟨bit,valid,(TickDelta.reduce valid h.limits).mpr
    ⟨yes.1,yes.2.1,yes.2.2.1,yes.2.2.2,post,rfl⟩⟩,output image fr res⟩

end Program.TickDeparture
