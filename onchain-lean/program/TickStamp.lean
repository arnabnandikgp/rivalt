import TickGeneration

namespace Program.TickStamp
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage WideMemory TickCell
open TickPatch TickStore TickDelta TickCounter TickInspect TickPost TickBody TickGeneration

/-! The two generation writes are disjoint. Only the eight bytes of the
new member need a frame exception outside the destination page. -/
structure Effect (s t : SvmState) (p m : Ptr) (d : Venue.Tick.Cell) : Prop where
  gen : (t.readU64 (p+4)).toNat = d.generation
  copy : (t.readU64 (m+19)).toNat = d.generation
  keep : ∀ j, ¬ inSpanNat (p+4) 8 j → ¬ inSpanNat (m+19) 8 j → t.mem j = s.mem j
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf s
  level : t.stackSp = s.stackSp

variable {s t : SvmState} {p a m : Ptr} {i : Nat} {raw : Raw} {x : Venue.Tick.Member}
    {c d : Venue.Tick.Cell} {stay : Bool}

theorem result (gen : (s.readU64 (p+4)).toNat = c.generation)
    (ok : accept (join c x stay)) (sep : m.toNat+83 ≤ p.toNat) (fit : p.toNat+60 ≤ 2^64) :
    Effect s (stamped s p m c x stay) p m (join c x stay) := by
  have j : (p+4).toNat = p.toNat+4 := u64_add_ofNat_toNat_noWrap (k := 4) (by omega)
  have k : (m+19).toNat = m.toNat+19 := u64_add_ofNat_toNat_noWrap (k := 19) (by omega)
  unfold stamped
  constructor
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      cellWord gen,UInt64.toNat_ofNat',Nat.mod_eq_of_lt ok.2]
  · rw [SvmState.readU64_writeU64_same,UInt64.toNat_ofNat',Nat.mod_eq_of_lt ok.2]
  · intro y out no
    unfold inSpanNat at out no
    rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]
    unfold bumped
    split
    · exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
    · rfl
  · unfold bumped; split <;> rfl
  · unfold bumped; split <;> rfl

structure Kept (s t : SvmState) (a m : Ptr) (i : Nat) (raw : Raw) (x : Venue.Tick.Member) : Prop where
  bits : (t.readU64 (a+33)).toNat = Wire.read raw.data 33 8
  slot : TickAdjust.Words t (ptr a i) (entry raw i)
  index : (t.readU8 (m+10)).toUInt64 = UInt64.ofNat i
  member : TickMemberActive.Fields t m x
  before : t.readU64 (wholeAt a i) = s.readU64 (wholeAt a i)
  whole : t.readU64 (m+75) = s.readU64 (m+75)

theorem preserved (h : AtCell s a m i raw x) (eff : Effect s t (ptr a i) m d) :
    Kept s t a m i raw x := by
  obtain ⟨mask,slot,word,top,off⟩ := layout h.data h.size h.off
  have sep := h.sep
  have j : (ptr a i+4).toNat = (ptr a i).toNat+4 := u64_add_ofNat_toNat_noWrap (k := 4) (by omega)
  have k : (m+19).toNat = m.toNat+19 := u64_add_ofNat_toNat_noWrap (k := 19) (by omega)
  have same (q : Ptr) (lo : m.toNat+27 ≤ q.toNat) (hi : q.toNat+8 ≤ 2^64)
      (out : q.toNat+8 ≤ (ptr a i).toNat+4 ∨ (ptr a i).toNat+12 ≤ q.toNat) :
      t.readU64 q = s.readU64 q :=
    MemBytes.readU64_of_mem_eq hi (fun y ge lt =>
      eff.keep y (by unfold inSpanNat;omega) (by unfold inSpanNat;omega))
  have wide (q : Ptr) (lo : m.toNat+27 ≤ q.toNat) (hi : q.toNat+16 ≤ 2^64)
      (out : q.toNat+16 ≤ (ptr a i).toNat+4 ∨ (ptr a i).toNat+12 ≤ q.toNat) :
      value t q = value s q :=
    WideMemory.unchanged hi (fun y ge lt =>
      eff.keep y (by unfold inSpanNat;omega) (by unfold inSpanNat;omega))
  have payload (n : Nat) (lo : 27 ≤ n) (hi : n ≤ 59) :
      value t (m+UInt64.ofNat n) = value s (m+UInt64.ofNat n) := by
    have pos : (m+UInt64.ofNat n).toNat = m.toNat+n := u64_add_ofNat_toNat_noWrap (by omega)
    exact wide _ (by omega) (by omega) (by omega)
  have field (n : Nat) (lo : 12 ≤ n) (hi : n ≤ 44) :
      value t (ptr a i+UInt64.ofNat n) = value s (ptr a i+UInt64.ofNat n) := by
    have pos : (ptr a i+UInt64.ofNat n).toNat = (ptr a i).toNat+n :=
      u64_add_ofNat_toNat_noWrap (by omega)
    exact wide _ (by omega) (by omega) (by omega)
  have words := TickAdjust.read s (ptr a i) (s.readU64 (wholeAt a i))
  rw [TickCell.decoded h.data h.size h.off] at words
  have order : (m+10).toNat = m.toNat+10 := u64_add_ofNat_toNat_noWrap (k := 10) (by omega)
  have cash : (m+75).toNat = m.toNat+75 := u64_add_ofNat_toNat_noWrap (k := 75) (by omega)
  have id : t.readU8 (m+10) = s.readU8 (m+10) :=
    eff.keep _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  refine ⟨?_,⟨(field 12 (by decide) (by decide)).trans words.qty,
    (field 28 (by decide) (by decide)).trans words.wt,(field 44 (by decide) (by decide)).trans words.funds⟩,
    by rw [id,h.index],⟨(payload 27 (by decide) (by decide)).trans h.member.qty,
      (payload 43 (by decide) (by decide)).trans h.member.weight,
      (payload 59 (by decide) (by decide)).trans h.member.cash⟩,
    same _ (by omega) (by omega) (by omega),same _ (by omega) (by omega) (by omega)⟩
  rw [same _ (by omega) (by omega) (by omega)]
  exact read64 h.data 33 (by rw [h.size];decide)

end Program.TickStamp
