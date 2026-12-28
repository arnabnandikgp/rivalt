import TickMemberLive

namespace Program.TickMemberClear
open LeanSVM LeanSVM.Verify Venue Wire WideMemory OwnerImage OwnerEvents
open TickMemberFrame TickMemberFunds

/-! The two overlapping clears cover all 27 location bytes. A
pending order changes only the first byte of this zero location. -/
def clear (dst cash : Ptr) : SolanaM Unit := do
  Wide.set dst 0 0
  Wide.set (dst+11) 0 0
  storeU64 dst 75 cash

structure Cleared (s t : SvmState) (dst cash : Ptr) : Prop where
  frame : Frame s t dst 0
  bytes : BytesAt t dst (Creation.zeros 27)
  whole : t.readU64 (dst+75) = cash

variable {s t : SvmState} {dst cash : Ptr}

theorem zeros {a : Ptr} (fit : Fits a) (zero : value s a = 0)
    (i : Nat) (small : i < 16) : s.mem (a+UInt64.ofNat i) = 0 := by
  have im := WideMemory.bytes s a fit
  rw [zero,show encode 16 0 = List.replicate 16 0 by decide] at im
  rw [im.data _ (by simpa using small),List.getElem_replicate]

theorem run (s : SvmState) (cap : dst.toNat+83 ≤ 2^64) (cash : Ptr) :
    ∃ t, clear dst cash s = .ok () t ∧ Cleared s t dst cash := by
  have d11 : (dst+11).toNat = dst.toNat+11 := upper dst cap 11 (by decide)
  have d75 : (dst+75).toNat = dst.toNat+75 := upper dst cap 75 (by decide)
  have f : Fits dst := by unfold Fits;omega
  have g : Fits (dst+11) := by unfold Fits;omega
  obtain ⟨u,one,a⟩ := WideOperation.set s f 0 0
  obtain ⟨v,two,b⟩ := WideOperation.set u g 0 0
  let w := v.writeU64 (dst+75) cash
  have keep (i : Ptr) (out : i.toNat < dst.toNat+75 ∨ dst.toNat+83 ≤ i.toNat) :
      w.mem i = v.mem i := MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  refine ⟨w,?_,⟨?_,b.quiet.trans a.quiet,?_⟩,⟨?_,?_⟩,SvmState.readU64_writeU64_same ..⟩
  · rw [clear,CollectSequence.bind one,CollectSequence.bind two];rfl
  · change v.stackSp.toNat+0 = _
    rw [b.level,a.level,Nat.add_zero]
  · intro i _ out
    rw [keep i (by omega),b.keep i (by unfold Outside inSpanNat;omega),
      a.keep i (by unfold Outside inSpanNat;omega)]
  · simp [Creation.zeros];omega
  · intro i hi
    simp only [Creation.zeros,List.length_replicate] at hi
    have pos := upper dst cap i (by omega)
    rw [keep _ (by omega)]
    simp only [Creation.zeros,List.getElem_replicate]
    by_cases lo : i < 11
    · rw [b.keep _ (by unfold Outside inSpanNat;omega)]
      exact zeros f a.eq i (by omega)
    · have last := zeros g b.eq (i-11) (by omega)
      rw [UInt64.add_assoc,show (11:Ptr) = UInt64.ofNat 11 by rfl,
        ← UInt64.ofNat_add,show 11+(i-11) = i by omega] at last
      exact last

theorem orders (h : Cleared s t dst cash) (cap : dst.toNat+83 ≤ 2^64) :
    let u := t.writeU8 dst 2
    Frame s u dst 0 ∧ BytesAt u dst (2 :: Creation.zeros 26) ∧ u.readU64 (dst+75) = cash := by
  have d75 : (dst+75).toNat = dst.toNat+75 := upper dst cap 75 (by decide)
  have next := StoreImage.byte h.bytes 0 2 (by decide)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at next
  refine ⟨⟨h.frame.level,next.quiet.trans h.frame.quiet,?_⟩,next.data,?_⟩
  · intro i above out
    exact (MemBytes.writeU8_mem_outside _ _ _ _ (by rintro rfl;omega)).trans (h.frame.keep i above out)
  · refine Eq.trans (MemBytes.readU64_of_mem_eq (by omega) ?_) h.whole
    intro i lo hi
    exact MemBytes.writeU8_mem_outside _ _ _ _ (by rintro rfl;omega)

end Program.TickMemberClear
