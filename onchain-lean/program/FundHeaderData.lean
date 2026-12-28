import FundRisk

namespace Program.FundHeaderData
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk

abbrev tag : UInt64 := 0x5df1e20ed95e4f86

theorem market {s : SvmState} {p : Ptr} {m : Raw}
    (im : BytesAt s p m.data) (fit : 46 ≤ m.data.length) :
    encode 4 (s.readU32 (p+42)).toNat = field m 42 4 := by
  obtain ⟨src,n⟩ := RegisterWrite.slice im 42 4 fit (by decide)
  apply List.ext_getElem (by rw [width,n])
  intro j hj h
  exact (Output.word32 (s := s) (p := p+42) rfl j hj).symm.trans (src.data j h)

theorem epochBytes {s : SvmState} {p old : Ptr} {a : Raw}
    (im : BytesAt s p a.data) (sz : a.data.length = 243) (eq : old.toNat = epoch a) :
    encode 8 old.toNat ++ encode 8 (FundContext.stop s p).toNat = field a 197 16 := by
  obtain ⟨src,n⟩ := RegisterWrite.slice im 197 16 (by omega) (by decide)
  have ev : (s.readU64 (p+197)).toNat = old.toNat := (read64 im 197 (by omega)).trans eq.symm
  have late : Output.Span s (p+197+UInt64.ofNat 8) (encode 8 (FundContext.stop s p).toNat) := by
    rw [show p+197+UInt64.ofNat 8 = p+205 from (FundObservation.add p 197 8).symm]
    exact Output.word64 rfl
  have both := Output.join (width ..) (Output.word64 ev) late
  apply List.ext_getElem (by rw [List.length_append,width,width,n])
  intro j hj h
  exact (both j hj).symm.trans (src.data j h)

theorem eventTag : encode 8 tag.toNat ++ [7] = ([134,79,94,217,14,226,241,93,7] : Bytes) := by decide

def beginEvent (p : Ptr) : SolanaM Unit := do
  Owner.seed p 0 (p+16) 240
  storeU64 (p+16) 0 tag
  storeU8 (p+16) 8 7

theorem start (s : SvmState) (p : Ptr) (fit : p.toNat+256 ≤ 2^64) :
    ∃ t, beginEvent p s = .ok () t ∧
      Chunk s t p 25 (EventBuffer.descriptor p 240 ++ [134,79,94,217,14,226,241,93,7]) := by
  have p8 : (p+8).toNat = p.toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have p16 : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  let a := s.writeU64 p (p+16)
  let b := a.writeU64 (p+8) 240
  let c := b.writeU64 (p+16) tag
  have one := FundChunk.word s p (p+16) (by omega)
  have two := one.join (FundChunk.word a (p+8) 240 (by omega)) rfl (by omega)
  have three := two.join (FundChunk.word b (p+16) tag (by omega)) rfl (by omega)
  have out := three.join (FundChunk.byte c (p+16+8) 7) (FundObservation.add p 16 8).symm (by omega)
  rw [List.append_assoc _ _ [7],eventTag] at out
  refine ⟨_,?_,out⟩
  simp only [beginEvent,Owner.seed,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,storeU8,rawStoreU8,
    UInt64.zero_add,UInt64.add_zero]
  rfl

end Program.FundHeaderData
