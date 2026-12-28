import FundObservation

namespace Program.FundDecisionData
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk

variable {s t : SvmState} {e q : Ptr} {a f : Raw} {y : Int × Nat} {p : Quotient}

theorem readback (im : BytesAt s (e+45) (observation a f y))
    (size : (field f (offset f) 72).length = 72)
    (small : y.2 ≤ 3600) (fit : y.1.natAbs < 2^127) :
    (s.readU32 (e+124)).toNat = y.2 ∧ FundSigned.signed (value s (e+128)) = y.1 := by
  let pre := [(FundFinalPlan.reason a f y).toUInt8] ++ field f (offset f) 72 ++
    encode 4 (config f).seconds ++ encode 2 (config f).cap
  have len : pre.length = 79 := by simp [pre,width,size]
  have total : (observation a f y).length = 99 := by simp [observation,size,enc,width]
  have cov := read32 im 79 (by omega)
  have integ := WideMemory.read im 83 (by omega)
  have n : (e+45+UInt64.ofNat 79) = e+124 := by rw [UInt64.add_assoc];rfl
  have d : (e+45+UInt64.ofNat 83) = e+128 := by rw [UInt64.add_assoc];rfl
  have part0 : Wire.read (observation a f y) 79 4 = y.2 := by
    change decode ((((pre ++ encode 4 y.2) ++ enc 16 y.1).drop 79).take 4) = _
    rw [List.append_assoc,FundSampleData.slice _ _ _ 79 4 len (width ..)]
    exact roundTrip _ _ (by omega)
  have part1 : Wire.read (observation a f y) 83 16 = WideDivide.pack y.1 := by
    have long : (pre ++ encode 4 y.2).length = 83 := by rw [List.length_append,len,width]
    change decode ((((pre ++ encode 4 y.2) ++ enc 16 y.1).drop 83).take 16) = _
    rw [List.drop_left' long,List.take_of_length_le (by rw [enc,width];decide)]
    have r : WideDivide.pack y.1 < 256^16 := by unfold WideDivide.pack;omega
    exact roundTrip 16 (WideDivide.pack y.1) r
  rw [n,part0] at cov
  rw [d,part1] at integ
  rw [cov,integ,FundSigned.representable _ fit]
  exact ⟨rfl,rfl⟩

theorem fraction (out : FundGrace.Output s t q p) (fit : q.toNat+48 ≤ 2^64) :
    BytesAt t q (FundSampleData.fraction p) := by
  have a16 : (q+16).toNat = q.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have a32 : (q+32).toNat = q.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  have v := WideMemory.bytes t q (by unfold Fits;omega)
  have r := WideMemory.bytes t (q+16) (by unfold Fits;omega)
  have d := WideMemory.bytes t (q+32) (by unfold Fits;omega)
  rw [out.quo] at v
  rw [out.rem] at r
  rw [out.den] at d
  refine ⟨by simp [FundSampleData.fraction,enc,width];omega,?_⟩
  unfold FundSampleData.fraction
  apply Output.join (n := 32) (by simp [enc,width]) _ d.data
  exact Output.join (n := 16) (by simp [enc,width]) v.data r.data

end Program.FundDecisionData
