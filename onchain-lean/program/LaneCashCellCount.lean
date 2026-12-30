import LaneCashSubtract

namespace Program.LaneCashCellCount
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open TickDelta (Limits)
open TickMemberActive (Fields)
open WideMemory (value Fits)
open GovernInput (Frame)
open LaneCashRemainder (valid)
open TickCell (Room cell)
open LaneCashCellCopy (Prepared)
open TickAdjust (Words)
variable {s t u : SvmState} {p m w b : Ptr} {c : Venue.Tick.Cell} {x : Venue.Tick.Member}
    {n : UInt32}

structure Input (s : SvmState) (p m : Ptr) (c : Venue.Tick.Cell) (x : Venue.Tick.Member) : Prop where
  room : Room s p 128
  above : s.stackSp.toNat ≤ m.toNat
  sep : m.toNat+83 ≤ p.toNat
  current : ∃ w, cell s p w = c
  member : Fields s m x
  valid : TickInspect.valid c x.q
  limits : Limits x
  pos : 0 < c.count

theorem unchanged (h : Input s p m c x) (fr : Frame s t 64) :
    t.readU32 p = s.readU32 p ∧ Words t p c ∧ Fields t m x := by
  obtain ⟨w,image⟩ := h.current
  obtain ⟨_,lo,cap⟩ := h.room
  have sep := h.sep
  have below := h.above
  have rp (i : Nat) (bound : i ≤ 44) :
      value t (p+UInt64.ofNat i) = value s (p+UInt64.ofNat i) := by
    have off : (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    exact WideMemory.unchanged (by unfold Fits;omega) (fun j _ _ => fr.keep j (by omega))
  have rm (i : Nat) (bound : i ≤ 59) :
      value t (m+UInt64.ofNat i) = value s (m+UInt64.ofNat i) := by
    have off : (m+UInt64.ofNat i).toNat = m.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    exact WideMemory.unchanged (by unfold Fits;omega) (fun j _ _ => fr.keep j (by omega))
  have old : Words s p c := by rw [← image];exact TickAdjust.read ..
  exact ⟨MemBytes.readU32_of_mem_eq (by omega) (fun j _ _ => fr.keep j (by omega)),
    ⟨(rp 12 (by decide)).trans old.qty,(rp 28 (by decide)).trans old.wt,
      (rp 44 (by decide)).trans old.funds⟩,
    (rm 27 (by decide)).trans h.member.qty,(rm 43 (by decide)).trans h.member.weight,
    (rm 59 (by decide)).trans h.member.cash⟩

theorem update (h : Input s p m c x) (copy : Prepared s t p b) (n : UInt32) :
    ∃ u, storeU32 b 0 n t = .ok () u ∧ Prepared s u p b ∧ u.readU32 b = n := by
  have low := h.room.above
  have lev := copy.frame.level
  rw [copy.address] at lev
  have cap := p.toNat_lt
  have off : (b+4).toNat = b.toNat+4 := u64_add_ofNat_toNat_noWrap (k:=4) (by omega)
  let u := t.writeU32 b n
  have count : storeU32 b 0 n t = .ok () u := by
    simp only [storeU32,rawStoreU32,UInt64.add_zero,u]
  refine ⟨u,count,⟨⟨copy.frame.level,?_,copy.frame.trace⟩,copy.address,?_⟩,?_⟩
  · intro j ge
    exact (MemBytes.writeU32_mem_outside t b j n (by omega) (by omega)).trans (copy.frame.keep j ge)
  · exact (MemBytes.readU64_writeU32_disj _ _ _ _ (by omega) (by omega) (by omega)).trans copy.generation
  · simp [u]

end Program.LaneCashCellCount
