import FundEvent

namespace Program.FundEventBody
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk FundEvent

def body (c : RiskWire.Clock) (m a f : Raw) (y : Int × Nat) :=
  header c m a ++ observation a f y ++ field a 181 16 ++ FundSampleData.fraction (delta a f y) ++
    enc 16 (index a f y)

structure Frame (s t : SvmState) (p : Ptr) : Prop where
  keep : ∀ j : Ptr, p.toNat+256 ≤ j.toNat → t.mem j = s.mem j
  quiet : traceOf t = traceOf s

variable {s t u : SvmState} {p q : Ptr} {a m f : Raw} {c : RiskWire.Clock} {y : Int × Nat}

theorem Frame.above {xs : Bytes} (h : Frame s t p) (im : BytesAt s q xs)
    (hi : p.toNat+256 ≤ q.toNat) : BytesAt t q xs :=
  move im (fun j lo _ => h.keep _ (by omega))

theorem frame (room : p.toNat+256 < 2^64) (stack : s.stackSp = p)
    (first : FundDecisionWrite.Effect s t (p+16) a f y)
    (last : FundIndex.Effect t u (p+16) a f y) : Frame s u p := by
  have pos (i : Nat) (small : i ≤ 208) :
      (p+16+UInt64.ofNat i).toNat = p.toNat+16+i := by
    rw [FundHeader.atOffset,u64_add_ofNat_toNat_noWrap (by omega)];omega
  have p45 : (p+16+45).toNat = p.toNat+16+45 := pos 45 (by decide)
  have p144 : (p+16+144).toNat = p.toNat+16+144 := pos 144 (by decide)
  have p160 : (p+16+160).toNat = p.toNat+16+160 := pos 160 (by decide)
  have p208 : (p+16+208).toNat = p.toNat+16+208 := pos 208 (by decide)
  refine ⟨?_,last.quiet.trans first.quiet⟩
  intro j hi
  exact (last.keep j (by unfold Outside inSpanNat;omega) (by unfold Outside inSpanNat;omega)).trans
    (first.keep j (by rw [stack];omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega))

theorem join (room : p.toNat+256 < 2^64) (stack : s.stackSp = p)
    (pre : Part s p (header c m a) 45) (sz : a.data.length = 243) (fs : f.data.length = 283)
    (count : Wire.read f.data 63 4 ≤ 32)
    (first : FundDecisionWrite.Effect s t (p+16) a f y)
    (last : FundIndex.Effect t u (p+16) a f y) :
    Part u p (body c m a f y) 224 := by
  have pos (i : Nat) (small : i ≤ 208) :
      (p+16+UInt64.ofNat i).toNat = p.toNat+16+i := by
    rw [FundHeader.atOffset,u64_add_ofNat_toNat_noWrap (by omega)];omega
  have p45 : (p+16+45).toNat = p.toNat+16+45 := pos 45 (by decide)
  have p144 : (p+16+144).toNat = p.toNat+16+144 := pos 144 (by decide)
  have p160 : (p+16+160).toNat = p.toNat+16+160 := pos 160 (by decide)
  have p208 : (p+16+208).toNat = p.toNat+16+208 := pos 208 (by decide)
  have beg : Part t p (header c m a) 45 := by
    apply pre.keep
    intro j low high
    exact first.keep j (by rw [stack];omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  have mark : (field f (offset f) 72).length = 72 := by simp [field,fs,offset];omega
  have len : (observation a f y).length = 99 := by simp [observation,mark,enc,width]
  have mid := beg.add first.observed len room
  have seen : Part u p (header c m a ++ observation a f y) 144 := by
    apply mid.keep
    intro j _ hi
    exact last.keep j (by unfold Outside inSpanNat;omega) (by unfold Outside inSpanNat;omega)
  have size : (field a 181 16).length = 16 := by simp [field,sz]
  have deltaLen : (FundSampleData.fraction (delta a f y)).length = 48 := by
    simp [FundSampleData.fraction,enc,width]
  have amt : BytesAt u (p+16+160) (FundSampleData.fraction (delta a f y)) := by
    apply move first.amount
    intro j lo hi
    exact last.keep j (by unfold Outside inSpanNat;omega) (by unfold Outside inSpanNat;omega)
  have before := seen.add last.before size room
  have fraction := before.add amt deltaLen room
  exact fraction.add last.after (width ..) room

end Program.FundEventBody
