import FundSampleEmit

namespace Program.FundWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents StoreImage ObserveWrite CreateMarginStore

variable {s t : SvmState} {n : Nat} {p q : Ptr} {xs : Bytes}

theorem pair (b : Block n s t p xs) (v : Nat) (eq : WideMemory.value s q = v)
    (fit : WideMemory.Fits q) (sep : Apart p q n 16) (i : Nat) (space : i+16 ≤ n) :
    ∃ u, Wide.copy (p+UInt64.ofNat i) q t = .ok () u ∧
      Block n s u p (Wire.put xs i (encode 16 v)) ∧ u.stackSp = t.stackSp := by
  have len := b.full
  have room := b.out.data.fits
  have atDst : (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  have old : WideMemory.value t q = v := by
    refine Eq.trans (WideMemory.unchanged fit ?_) eq
    intro y lo hi
    apply b.out.frame
    unfold Apart at sep
    unfold inSpanNat
    omega
  have fits : WideMemory.Fits (p+UInt64.ofNat i) := by unfold WideMemory.Fits;omega
  obtain ⟨u,op,d⟩ := WideOperation.copy t fits q
  rw [old] at d
  have data := WideMemory.bytes u _ fits
  rw [d.eq] at data
  refine ⟨u,op,b.step i (by rw [width];exact space) ?_,d.level⟩
  exact StoreImage.put b.out.data i _ (by rw [width];omega) (by rw [width];decide) data.data
    (by rw [width];exact d.keep) d.quiet

theorem small (b : Block n s t p xs) (v : Nat) (eq : (s.readU32 q).toNat = v)
    (fit : q.toNat+4 ≤ 2^64) (sep : Apart p q n 4) (i : Nat) (space : i+4 ≤ n) :
    Block n s (t.writeU32 (p+UInt64.ofNat i) (t.readU32 q)) p (Wire.put xs i (encode 4 v)) := by
  have len := b.full
  have room := b.out.data.fits
  have atDst : (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  have old : t.readU32 q = s.readU32 q := by
    apply MemBytes.readU32_of_mem_eq fit
    intro y lo hi
    apply b.out.frame
    unfold Apart at sep
    unfold inSpanNat
    omega
  apply b.step i (by rw [width];exact space)
  apply StoreImage.put b.out.data i (encode 4 v) (by rw [width];omega) (by rw [width];decide)
  · exact Output.word32 (by rw [MemBytes.readU32_writeU32_self,old,eq])
  · intro y no
    rw [width] at no
    unfold inSpanNat at no
    exact MemBytes.writeU32_mem_outside _ _ _ _ (by omega) (by omega)
  · rfl

theorem next (b : Block n s t p xs) (i : Nat) (v : UInt64) (room : i+8 ≤ n) :
    Block n s (t.writeU64 (p+UInt64.ofNat i) v) p (Wire.put xs i (encode 8 v.toNat)) :=
  b.step i (by rw [width];exact room) (StoreImage.word b.out.data i v (by rw [b.full];exact room))

theorem initial (im : BytesAt s p xs) (len : xs.length = n) : Block n s s p xs :=
  ⟨len,im,fun _ _ => rfl,rfl⟩

end Program.FundWrite
