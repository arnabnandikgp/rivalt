import ReleaseIndexed

namespace Program.ReleaseInactive
open LeanSVM LeanSVM.Verify Venue Wire CashWire Governance OwnerImage TickRecord TickRule
open ReleaseChanged

/-! Flat and pending-order positions still advance the record and emit
the two empty member fields. There is no page or member write. -/
def clear (orders : Bool) : Bytes := if orders then 2 :: Creation.zeros 26 else Creation.zeros 27

structure Input (s : SvmState) (ctx r : Ptr) (d l rec : Raw) (x y : Venue.Tick.Member)
    (orders : Bool) : Prop where
  link : Metadata l rec x y orders
  pending : orders = true → read rec.data 92 16 = 0
  flat : orders = false → x.q = 0 ∧ byte rec 81 = 0
  data : Record s ctx r rec
  member : BytesAt s (ctx+328) (clear orders)
  domain : key rec 42 = d.account.key
  room : 256 ≤ s.stackSp.toNat
  old : present s (ctx+240) = false
  lo : s.stackSp.toNat ≤ (ctx+240).toNat
  order : (ctx+240).toNat+83 ≤ (ctx+328).toNat

variable {s t : SvmState} {ctx r layout seq : Ptr} {d l rec : Raw} {x y : Venue.Tick.Member} {orders : Bool}

theorem length (orders : Bool) : (clear orders).length = 27 := by cases orders <;> rfl

theorem previous (h : Input s ctx r d l rec x y orders) : (field rec 81 27).head? ≠ some 1 := by
  have eq : (field rec 81 27).head? = some (byte rec 81) := by
    have len : (rec.data.drop 81).length = 43 := by rw [List.length_drop,h.data.size]
    unfold field byte Wire.read
    cases eq : rec.data.drop 81 with
    | nil => rw [eq] at len;contradiction
    | cons v vs => simp [decode]
  rw [eq]
  cases orders
  · rw [(h.flat rfl).2];decide
  · rw [beq_iff_eq.mp h.link.pending];decide

theorem start (h : Input s ctx r d l rec x y orders) (layout : Ptr) :
    ∃ t, Tick.migrate ctx layout r s = .ok () t ∧
      StoreImage.Updated s t r (update rec (clear orders)).data ∧ t.stackSp = s.stackSp ∧
      ReleaseRecordEvent.Input t ctx r d l rec (clear orders) ∧
      present t (ctx+240) = false ∧ present t (ctx+328) = false := by
  obtain ⟨t,op,out,level⟩ := TickRecord.inactive h.data orders h.member layout
  have sep := h.data.sep
  have ord := h.order
  have low := h.lo
  have endAt := h.data.image.fits
  have sz := h.data.size
  have keep (j : Ptr) (lt : j.toNat < r.toNat) : t.readU8 j = s.readU8 j :=
    out.frame j (by unfold inSpanNat;omega)
  refine ⟨t,op,out,level,⟨out.data,sz,length orders,h.domain,h.link.id,by rw [level];exact h.room,
    by rw [level];exact low,by rw [level];omega,sep,ord⟩,?_,?_⟩
  · rw [present,keep _ (by omega)];exact h.old
  · rw [present,keep _ (by omega)]
    have mem := h.member
    cases orders
    · rw [TickMemberTag.head (b := 0) (xs := Creation.zeros 26) mem];decide
    · rw [TickMemberTag.head (b := 2) (xs := Creation.zeros 26) mem];decide

theorem exhausted (h : Input s ctx r d l rec x y orders) (layout : Ptr)
    (no : Transfer.next (word rec 108) = none) :
    ∃ t, ReleaseIndexed.run ctx layout r s = .err 6010 t ∧
      StoreImage.Updated s t r (update rec (clear orders)).data := by
  obtain ⟨u,op,out,_,ih,_⟩ := start h layout
  exact ⟨u,by rw [ReleaseIndexed.run,CollectSequence.bind op,ReleaseRecordEvent.exhausted ih no],out⟩

theorem receipt (h : Input s ctx r d l rec x y orders) (layout : Ptr)
    (yes : Transfer.next (word rec 108) = some seq) (e : Env) (xs : List Raw) :
    Venue.Tick.migrate e l rec xs x y orders = some ⟨xs,[],clear orders⟩ ∧
    ∃ u, ReleaseIndexed.run ctx layout r s = .ok () u ∧
      BytesAt u r (ReleaseRevision.record rec (clear orders) seq).data ∧
      OwnerEvents.traceOf u = OwnerEvents.traceOf (OwnerTriple.logged s
        [Venue.Release.changeLog d l rec seq x y (clear orders)]) ∧
      u.stackSp.toNat+256 = s.stackSp.toNat ∧
      ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → ¬ inSpanNat r 124 j → u.mem j = s.mem j := by
  obtain ⟨t,op,out,level,ih,old,dest⟩ := start h layout
  have active : (clear orders).head? ≠ some 1 := by cases orders <;> decide
  obtain ⟨u,event,post⟩ := ReleaseRecordEvent.emitted (x := x) (y := y) ih yes
    (old.trans (decide_eq_false (previous h)).symm) (dest.trans (decide_eq_false active).symm)
    (old.trans dest.symm) (by rw [old];simp)
  have size := TickRecord.size h.data.size (length orders)
  have fit := out.data.fits
  have addr : (r+108).toNat = r.toNat+108 := u64_add_ofNat_toNat_noWrap (k := 108) (by omega)
  refine ⟨TickRule.inactive h.link h.pending h.flat e xs,u,
    (bind_ok_iff ..).mpr ⟨(),t,op,event⟩,post.data,
    post.trace.trans (OwnerEmit.loggedTrace _ out.quiet),by rw [post.level,level],?_⟩
  intro j ge outside
  exact (post.keep j (by rw [level];exact ge) (by unfold inSpanNat at *;omega)).trans
    (out.frame j (by rw [size];exact outside))

end Program.ReleaseInactive
