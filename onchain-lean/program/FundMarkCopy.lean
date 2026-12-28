import FundChunk

namespace Program.FundMarkCopy
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk

def save (p k : Ptr) : SolanaM Unit := do
  Wide.copy p k
  Wide.copy (p+16) (k+16)
  Wide.copy (p+32) (k+32)
  Wide.copy (p+48) (k+48)
  storeU64 p 64 (← loadU64 k 64)

variable {s t : SvmState} {p k : Ptr} {xs : Bytes} {n : Nat}
    (im : BytesAt s k xs) (len : xs.length = 72) (sep : p.toNat+72 ≤ k.toNat)

include im len sep in
theorem more (a : Chunk s t p n (xs.take n)) (space : n+16 ≤ 72) :
    ∃ u, Wide.copy (p+UInt64.ofNat n) (k+UInt64.ofNat n) t = .ok () u ∧
      Chunk s u p (n+16) (xs.take (n+16)) := by
  have pos := k.toNat_lt
  have atDst : (p+UInt64.ofNat n).toNat = p.toNat+n := u64_add_ofNat_toNat_noWrap (by omega)
  have keep := a.keep im (.inl (by omega))
  obtain ⟨u,op,out⟩ := copy (p := p+UInt64.ofNat n) (part keep n 16 (by omega))
    (by simp;omega) (by unfold Fits;omega)
  rw [List.take_add]
  exact ⟨u,op,a.join out rfl (by omega)⟩

include im len sep in
theorem run :
    ∃ u, save p k s = .ok () u ∧ Chunk s u p 72 xs := by
  have pos := k.toNat_lt
  have room := im.fits
  have nil : Chunk s s p 0 (xs.take 0) := by
    simp only [List.take_zero]
    exact ⟨rfl,⟨⟨by simp;omega,by intro i hi;simp at hi⟩,fun _ _ => rfl,rfl⟩,rfl⟩
  obtain ⟨u,one,a⟩ := more im len sep nil (by decide)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,UInt64.add_zero] at one
  obtain ⟨v,two,b⟩ := more im len sep a (by decide)
  obtain ⟨w,three,c⟩ := more im len sep b (by decide)
  obtain ⟨z,four,d⟩ := more im len sep c (by decide)
  have atDst : (p+64).toNat = p.toNat+64 := u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  have tail := part (d.keep im (.inl (by omega))) 64 8 (by omega)
  have eq : encode 8 (z.readU64 (k+64)).toNat = (xs.drop 64).take 8 :=
    ObserveRiskWrite.load64 tail (by simp;omega)
  have last := FundChunk.word z (p+64) (z.readU64 (k+64)) (by omega)
  rw [eq] at last
  have all := d.join last rfl (by omega)
  change Chunk s _ p 72 (xs.take 64 ++ (xs.drop 64).take 8) at all
  rw [← List.take_add,List.take_of_length_le (by omega)] at all
  refine ⟨_,?_,all⟩
  exact (bind_ok_iff ..).mpr ⟨(),_,one,(bind_ok_iff ..).mpr ⟨(),_,two,
    (bind_ok_iff ..).mpr ⟨(),_,three,(bind_ok_iff ..).mpr ⟨(),_,four,rfl⟩⟩⟩⟩

end Program.FundMarkCopy
