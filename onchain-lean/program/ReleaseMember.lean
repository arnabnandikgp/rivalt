import ReleaseRevision

namespace Program.ReleaseMember
open LeanSVM LeanSVM.Verify Venue Wire CashWire Governance OwnerImage WideMemory TickMemberActive
open TickLocationImage

/-! Obtain all 75 event bytes from the member's location and its
three wide values. Nothing in the remaining eight bytes is logged. -/
def payload (loc : Bytes) (x : Venue.Tick.Member) : Bytes :=
  loc ++ Cross.enc 16 x.q ++ Cross.enc 16 x.weight ++ Cross.enc 16 x.cash

structure Image (s : SvmState) (p : Ptr) (loc : Bytes) (x : Venue.Tick.Member) : Prop where
  data : BytesAt s p loc
  length : loc.length = 27
  active : loc.head? = some 1
  fields : Fields s p x
  above : s.stackSp.toNat ≤ p.toNat
  room : p.toNat+75 ≤ 2^64

variable {s t : SvmState} {p : Ptr} {loc : Bytes} {x : Venue.Tick.Member}

theorem log (h : Image s p loc x) : Venue.Release.memberLog loc x = payload loc x ∧
    ReleaseChanged.present s p = true ∧ FundBuffer.Source s p (payload loc x) ∧
    (payload loc x).length = 75 := by
  have room := h.room
  have a : (p+27).toNat = p.toNat+27 := u64_add_ofNat_toNat_noWrap (k := 27) (by omega)
  have b : (p+43).toNat = p.toNat+43 := u64_add_ofNat_toNat_noWrap (k := 43) (by omega)
  have c : (p+59).toNat = p.toNat+59 := u64_add_ofNat_toNat_noWrap (k := 59) (by omega)
  have q := WideMemory.bytes s (p+27) (by unfold WideMemory.Fits;omega)
  have w := WideMemory.bytes s (p+43) (by unfold WideMemory.Fits;omega)
  have z := WideMemory.bytes s (p+59) (by unfold WideMemory.Fits;omega)
  rw [h.fields.qty] at q
  rw [h.fields.weight] at w
  rw [h.fields.cash] at z
  have first : Output.Span s p (loc ++ Cross.enc 16 x.q) := Output.join h.length h.data.data q.data
  have second : Output.Span s p (loc ++ Cross.enc 16 x.q ++ Cross.enc 16 x.weight) :=
    Output.join (n := 43) (by simp [h.length,Cross.enc,width]) first w.data
  have body : Output.Span s p (payload loc x) :=
    Output.join (n := 59) (by simp [h.length,Cross.enc,width]) second z.data
  have len : (payload loc x).length = 75 := by simp [payload,h.length,Cross.enc,width]
  refine ⟨by simp [Venue.Release.memberLog,h.active,payload],?_,⟨⟨by rw [len];exact room,body⟩,h.above⟩,len⟩
  have yes := h.active
  cases loc with
  | nil => contradiction
  | cons v vs =>
    rw [ReleaseChanged.present,TickMemberTag.head h.data]
    simp at yes
    rw [yes];rfl

theorem move (h : Image s p loc x) (low : t.stackSp.toNat ≤ p.toNat)
    (eq : ∀ j : Ptr, p.toNat ≤ j.toNat → j.toNat < p.toNat+75 → t.mem j = s.mem j) :
    Image t p loc x := by
  have len := h.length
  have endAt := h.room
  have keep (k : Nat) (bound : k ≤ 59) : value t (p+UInt64.ofNat k) = value s (p+UInt64.ofNat k) := by
    have pos : (p+UInt64.ofNat k).toNat = p.toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
    exact unchanged (by unfold WideMemory.Fits;omega) (fun j ge lt => eq j (by omega) (by omega))
  exact ⟨FundEvent.move h.data (fun j ge lt => eq j ge (by omega)),len,h.active,
    ⟨(keep 27 (by decide)).trans h.fields.qty,(keep 43 (by decide)).trans h.fields.weight,
      (keep 59 (by decide)).trans h.fields.cash⟩,low,endAt⟩

theorem location {whereAt : Venue.Tick.Location} {g : Nat}
    (head : BytesAt s p (locationBytes whereAt)) (gen : (s.readU64 (p+19)).toNat = g)
    (room : p.toNat+27 ≤ 2^64) : BytesAt s p (Venue.Tick.location whereAt g) := by
  rw [TickLocationImage.location]
  exact ⟨by rw [List.length_append,TickLocationImage.length,width];exact room,
    Output.join (TickLocationImage.length _) head.data (Output.word64 gen)⟩

end Program.ReleaseMember
