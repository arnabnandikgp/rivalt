import FundHeader

namespace Program.FundEvent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk

/-! The prefix contains the logging descriptor. Each field thereafter is
at an offset relative to the first event byte. -/
structure Part (s : SvmState) (p : Ptr) (xs : Bytes) (n : Nat) : Prop where
  im : BytesAt s p (EventBuffer.descriptor p 240 ++ xs)
  len : xs.length = n

variable {s t : SvmState} {p q : Ptr} {xs ys : Bytes} {n m : Nat}

theorem move (im : BytesAt s p xs) (same : ∀ j : Ptr, p.toNat ≤ j.toNat →
    j.toNat < p.toNat+xs.length → t.mem j = s.mem j) : BytesAt t p xs := by
  refine ⟨im.fits,?_⟩
  intro i hi
  have pos : (p+UInt64.ofNat i).toNat = p.toNat+i :=
    u64_add_ofNat_toNat_noWrap (by have := im.fits;omega)
  rw [same _ (by omega) (by omega),im.data]

theorem Part.size (h : Part s p xs n) :
    (EventBuffer.descriptor p 240 ++ xs).length = 16+n := by
  simp [EventBuffer.descriptor,width,h.len];omega

theorem Part.keep (h : Part s p xs n) (same : ∀ j : Ptr, p.toNat ≤ j.toNat →
    j.toNat < p.toNat+16+n → t.mem j = s.mem j) : Part t p xs n :=
  ⟨move h.im (by rw [h.size,← Nat.add_assoc];exact same),h.len⟩

theorem Part.add (h : Part s p xs n) (im : BytesAt s q ys) (len : ys.length = m)
    (space : p.toNat+256 < 2^64) (small : n ≤ 240 := by decide)
    (addr : q = p+16+UInt64.ofNat n := by rfl) :
    Part s p (xs++ys) (n+m) := by
  rw [FundHeader.atOffset] at addr
  have fit := im.fits
  have pos : q.toNat = p.toNat+(16+n) := by
    rw [addr,u64_add_ofNat_toNat_noWrap (by omega)]
  rw [addr] at im
  refine ⟨?_,by rw [List.length_append,h.len,len]⟩
  rw [← List.append_assoc]
  exact ⟨by rw [List.length_append,h.size];omega,Output.join h.size h.im.data im.data⟩

theorem Part.emit (h : Part s p xs 240) (high : Ptr) (room : p.toNat+256 ≤ high.toNat) :
    sysLogData p 1 s = .ok () (OwnerTriple.logged s [xs]) := by
  have frame : EventBuffer.Sized 256 {s with stackSp := high} s p
      (EventBuffer.descriptor p 240 ++ xs) := ⟨room,h.im.data,fun _ _ => rfl,rfl⟩
  exact EventBuffer.finishAt 240 (by decide) frame h.len

theorem Part.appendWord (h : Part s p xs n) (save : Chunk s t q 8 ys)
    (space : p.toNat+256 < 2^64) (small : n ≤ 240 := by decide)
    (addr : q = p+16+UInt64.ofNat n := by rfl) : Part t p (xs++ys) (n+8) := by
  have pos : q.toNat = p.toNat+(16+n) := by
    rw [addr,FundHeader.atOffset,u64_add_ofNat_toNat_noWrap (by omega)]
  have pre : Part t p xs n := h.keep (fun j _ hi => save.frame j (by unfold inSpanNat;omega))
  exact pre.add save.write.data save.len space small addr

theorem Part.block {raw : Bytes} {k : Nat} (h : Part s p xs n)
    (b : ObserveWrite.Block k s t q raw) (room : p.toNat+256 ≤ q.toNat)
    (small : n ≤ 240 := by decide) : Part t p xs n := by
  apply h.keep
  intro j _ hi
  exact b.out.frame _ (by unfold inSpanNat;omega)

end Program.FundEvent
