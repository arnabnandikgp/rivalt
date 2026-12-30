import TickCredited

namespace Program.TickArrival
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage TickCell
open TickPatch TickDelta TickInspect TickBody TickGeneration TickEnter

/-! The destination generation is written into both the cell and member.
All remaining writes above scratch are confined to the three page fields. -/
def accepts (raw : Raw) (i : Nat) (x : Venue.Tick.Member) (cap : Ptr) (stay : Bool)
    (d : Venue.Tick.Cell) :=
  occupied raw i ∧ valid (entry raw i) x.q ∧ Venue.Tick.insert (entry raw i) x cap.toNat stay = some d

structure Post (s t : SvmState) (a m : Ptr) (loc : Venue.Tick.Location) (raw : Raw)
    (d : Venue.Tick.Cell) : Prop where
  data : BytesAt t a (Venue.Tick.writeCell raw loc d).data
  generation : (t.readU64 (m+19)).toNat = d.generation
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → outside a loc.offset j →
    ¬ inSpanNat (m+19) 8 j → t.mem j = s.mem j
  level : t.stackSp.toNat+224 = s.stackSp.toNat
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf s

variable {s t v w : SvmState} {a m cap : Ptr} {i : Nat} {raw : Raw} {x : Venue.Tick.Member}
    {loc : Venue.Tick.Location} {d : Venue.Tick.Cell} {stay : Bool}

theorem output (h : AtCell v a m loc.offset raw x) (fr : GovernInput.Frame s v 112)
    (eff : TickStamp.Effect v w (ptr a loc.offset) m d) (res : Result w t a loc.offset raw d) :
    Post s t a m loc raw d := by
  obtain ⟨u,writes,stack,last⟩ := res.out
  have lo := h.lo
  have hi := h.sep
  have lev := fr.level
  have endAt := last.level
  rw [stack,eff.level] at endAt
  obtain ⟨mask,slot,word,top,off⟩ := TickCounter.layout h.data h.size h.off
  have pos : (m+19).toNat = m.toNat+19 := u64_add_ofNat_toNat_noWrap (k := 19) (by omega)
  have gen : (ptr a loc.offset+4).toNat = (ptr a loc.offset).toNat+4 :=
    u64_add_ofNat_toNat_noWrap (k := 4) (by omega)
  have old (j : Ptr) (out : outside a loc.offset j) (ex : ¬ inSpanNat (m+19) 8 j) :
      w.mem j = v.mem j := eff.keep j (by unfold outside inSpanNat at out;unfold inSpanNat;omega) ex
  have im := updated h.data h.size loc h.off writes
    (fun j ge out => old j out (by unfold inSpanNat;omega))
  refine ⟨FundEvent.move im (fun j ge _ => last.keep j (by rw [stack,eff.level];omega)),
    ?_,?_,by omega,last.trace.trans (writes.trace.trans (eff.trace.trans fr.trace))⟩
  · have eq : t.readU64 (m+19) = w.readU64 (m+19) := by
      apply MemBytes.readU64_of_mem_eq (by omega)
      intro j ge lt
      rw [last.keep j (by rw [stack,eff.level];omega),writes.keep j (by unfold outside inSpanNat;omega)]
    rw [eq,eff.copy]
  · intro j above out ex
    exact (last.keep j (by rw [stack,eff.level];omega)).trans
      ((writes.keep j out).trans ((old j out ex).trans (fr.keep j above)))

theorem decision (h : Input s a m i raw x) (old : stay = true → 0 < (entry raw i).generation) :
    (∃ t, Tick.arrive a m cap stay s = .ok () t) ↔
      ∃ d, accepts raw i x cap stay d := by
  obtain ⟨v,_,image,_,inspect⟩ := TickBody.start h
  rw [parts]
  constructor
  · rintro ⟨t,ok⟩
    obtain ⟨p,u,op,next⟩ := (bind_ok_iff ..).mp ok
    obtain ⟨bit,valid,hp,hu⟩ := (inspect p u).mp op
    subst p u
    obtain ⟨yes,run⟩ := (started image cap stay).mp next
    obtain ⟨z,_,_,effect⟩ := TickCredited.changed image valid yes cap
    obtain ⟨post,qty,_⟩ := (effect t).mp run
    exact ⟨_,bit,valid,(TickDelta.increase valid h.limits old).mpr ⟨yes.2,yes.1,qty,post,rfl⟩⟩
  · rintro ⟨d,bit,valid,insert⟩
    obtain ⟨gen,num,qty,post,_⟩ := (TickDelta.increase valid h.limits old).mp insert
    have yes : accept (join (entry raw i) x stay) := ⟨num,gen⟩
    obtain ⟨t,_,_,effect⟩ := TickCredited.changed image valid yes cap
    exact ⟨t,(bind_ok_iff ..).mpr ⟨_,_,(inspect _ _).mpr ⟨bit,valid,rfl,rfl⟩,
      (started image cap stay).mpr ⟨yes,(effect t).mpr ⟨post,qty,rfl⟩⟩⟩⟩

theorem receipt (h : Input s a m loc.offset raw x)
    (old : stay = true → 0 < (entry raw loc.offset).generation)
    (op : Tick.arrive a m cap stay s = .ok () t) :
    ∃ d, accepts raw loc.offset x cap stay d ∧ Post s t a m loc raw d := by
  obtain ⟨v,fr,image,_,inspect⟩ := TickBody.start h
  rw [parts,bind_ok_iff] at op
  obtain ⟨p,u,start,next⟩ := op
  obtain ⟨bit,valid,hp,hu⟩ := (inspect p u).mp start
  subst p u
  obtain ⟨yes,run⟩ := (started image cap stay).mp next
  obtain ⟨z,eff,res,effect⟩ := TickCredited.changed image valid yes cap
  obtain ⟨post,qty,eq⟩ := (effect t).mp run
  subst z
  exact ⟨_,⟨bit,valid,(TickDelta.increase valid h.limits old).mpr ⟨yes.2,yes.1,qty,post,rfl⟩⟩,
    output image fr eff res⟩

end Program.TickArrival
