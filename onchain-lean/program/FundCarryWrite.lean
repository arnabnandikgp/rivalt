import FundEpoch

namespace Program.FundCarryWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk

/-! Copy the replacement boundary from the snapshot, including the
original publication time. The acceptance time comes from funding. -/
def save (p k accepted : Ptr) : SolanaM Unit := do
  Wide.copy k (p+135)
  storeU64 k 16 (← loadU64 p 127)
  storeU64 k 24 accepted
  Wide.copy (k+32) (p+79)
  Wide.copy (k+48) (p+95)
  storeU64 k 64 (← loadU64 p 111)

variable {s t : SvmState} {p k : Ptr} {a : Raw} {n : Nat} {xs : Bytes}
    (im : BytesAt s p a.data) (len : a.data.length = 243) (sep : p.toNat+243 ≤ k.toNat)
    (room : k.toNat+72 ≤ 2^64)

include im len sep room in
theorem pair (h : Chunk s t k n xs) (i : Nat) (size : i+16 ≤ 243) (fit : n+16 ≤ 72) :
    ∃ u, Wide.copy (k+UInt64.ofNat n) (p+UInt64.ofNat i) t = .ok () u ∧
      Chunk s u k (n+16) (xs++field a i 16) := by
  have current := h.keep im (.inr (by omega))
  obtain ⟨src,width⟩ := RegisterWrite.slice current i 16 (by omega) (by decide)
  have pos : (k+UInt64.ofNat n).toNat = k.toNat+n := u64_add_ofNat_toNat_noWrap (by omega)
  obtain ⟨u,op,out⟩ := FundChunk.copy (p := k+UInt64.ofNat n) src width (by unfold Fits;omega)
  exact ⟨u,op,h.join out rfl (by omega)⟩

include im len sep room in
theorem single (h : Chunk s t k n xs) (i : Nat) (size : i+8 ≤ 243) (fit : n+8 ≤ 72) :
    Chunk s (t.writeU64 (k+UInt64.ofNat n) (t.readU64 (p+UInt64.ofNat i))) k (n+8)
      (xs ++ field a i 8) := by
  have current := h.keep im (.inr (by omega))
  obtain ⟨src,width⟩ := RegisterWrite.slice current i 8 (by omega) (by decide)
  have pos : (k+UInt64.ofNat n).toNat = k.toNat+n := u64_add_ofNat_toNat_noWrap (by omega)
  have out := FundChunk.word t (k+UInt64.ofNat n) (t.readU64 (p+UInt64.ofNat i)) (by omega)
  rw [ObserveRiskWrite.load64 src width] at out
  exact h.join out rfl (by omega)

include im len sep room in
theorem run (accepted : Ptr) :
    ∃ u, save p k accepted s = .ok () u ∧
      Chunk s u k 72 (ObserveBoundary.boundary a accepted) := by
  obtain ⟨src,width⟩ := RegisterWrite.slice im 135 16 (by omega) (by decide)
  obtain ⟨t,op,b⟩ := FundChunk.copy (p := k) src width (by unfold Fits;omega)
  have c := single im len sep room b 127 (by decide) (by decide)
  let v := t.writeU64 (k+16) (t.readU64 (p+127))
  have pos : (k+24).toNat = k.toNat+24 := u64_add_ofNat_toNat_noWrap (k := 24) (by omega)
  have d := c.join (FundChunk.word v (k+24) accepted (by omega)) rfl (by omega)
  obtain ⟨w,one,j⟩ := pair im len sep room d 79 (by decide) (by decide)
  obtain ⟨z,two,o⟩ := pair im len sep room j 95 (by decide) (by decide)
  have out := single im len sep room o 111 (by decide) (by decide)
  have fields : field a 79 40 = field a 79 16 ++ field a 95 16 ++ field a 111 8 := by
    unfold field
    rw [show 40 = 16+(16+8) by rfl,List.take_add,List.drop_drop,
      List.take_add (i := 16) (j := 8),List.drop_drop,List.append_assoc]
  rw [ObserveBoundary.boundary,fields,← List.append_assoc,← List.append_assoc]
  refine ⟨_,?_,out⟩
  exact (bind_ok_iff ..).mpr ⟨(),_,op,(bind_ok_iff ..).mpr ⟨t.readU64 (p+127),t,rfl,
    (bind_ok_iff ..).mpr ⟨(),v,rfl,(bind_ok_iff ..).mpr ⟨(),_,rfl,
      (bind_ok_iff ..).mpr ⟨(),_,one,(bind_ok_iff ..).mpr ⟨(),_,two,rfl⟩⟩⟩⟩⟩⟩

end Program.FundCarryWrite
