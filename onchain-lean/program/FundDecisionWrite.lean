import FundDecisionData

namespace Program.FundDecisionWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk

def save (e k tmp period : Ptr) (cap : UInt16) (covered : UInt32) (stop now why : Ptr) :
    SolanaM Unit := do
  FundObservation.save e k tmp period cap covered why
  FundDecision.branch k e period cap.toUInt64 stop now why

structure Input (s : SvmState) (e k tmp : Ptr) (cap : UInt16) (covered : UInt32)
    (stop now : Ptr) (a f : Raw) (y : Int × Nat) : Prop where
  valid : FundConfig.Valid f
  capWord : cap.toNat = (config f).cap
  count : covered.toNat = y.2
  integral : BytesAt s tmp (enc 16 y.1)
  low : tmp.toNat+16 ≤ e.toNat
  room : 80 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ e.toNat
  high : e.toNat+208 ≤ k.toNat
  mark : BytesAt s k (field f (offset f) 72)
  size : (field f (offset f) 72).length = 72
  price : FundSigned.signed (value s k) = int f (offset f) 16
  span : y.2 ≤ (config f).seconds
  mag : y.1.natAbs ≤ 10^21*y.2
  closed : stop.toNat = close a
  bound : stop.toNat < 2^63
  time : now.toNat < 2^63

structure Effect (s t : SvmState) (e : Ptr) (a f : Raw) (y : Int × Nat) : Prop where
  observed : BytesAt t (e+45) (observation a f y)
  amount : BytesAt t (e+160) (FundSampleData.fraction (delta a f y))
  ticks : value t (e+160) = WideDivide.pack (delta a f y).ticks
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → ¬inSpanNat (e+45) 99 j →
    ¬inSpanNat (e+160) 48 j → t.mem j = s.mem j
  level : t.stackSp.toNat ≤ s.stackSp.toNat
  quiet : traceOf t = traceOf s

variable {s t : SvmState} {e k tmp stop now : Ptr} {cap : UInt16} {covered : UInt32}
    {a f : Raw} {y : Int × Nat} (h : Input s e k tmp cap covered stop now a f y)

include h in
theorem input (ch : Chunk s t (e+45) 99 (observation a f y)) :
    FundDecision.Input t k e cap.toUInt64 stop now f y := by
  have lim := k.toNat_lt
  have high := h.high
  have low := h.below
  have profile := (FundContext.profile f).2
  have len := h.span
  have mag := h.mag
  have pos : (e+45).toNat = e.toNat+45 := FundObservation.pos (by omega) 45
  obtain ⟨coverage,integral⟩ := FundDecisionData.readback ch.write.data h.size (by omega) (by omega)
  have size := h.mark.fits
  rw [h.size] at size
  have price : value t k = value s k := by
    apply WideMemory.unchanged (by unfold Fits;omega)
    intro j lo _
    exact ch.frame _ (by unfold inSpanNat;omega)
  exact ⟨by rw [ch.level];exact h.room,by rw [ch.level];exact low,by omega,
    by rw [UInt16.toNat_toUInt64,h.capWord],h.valid,coverage,by rw [price,h.price],integral,
    len,mag,h.bound,h.time⟩

include h in
theorem run :
    Spec s (save e k tmp (FundContext.period f) cap covered stop now (FundFinalPlan.reason a f y))
      (FundDecision.Allowed f (close a) now.toNat y.2) (fun t => Effect s t e a f y) := by
  have lim := k.toNat_lt
  have high := h.high
  have low := h.below
  have room : e.toNat+208 ≤ 2^64 := by omega
  obtain ⟨u,op,ch⟩ := FundObservation.run h.capWord h.count h.integral h.low room h.high h.mark h.size a
  have d := FundDecision.run (input h ch)
  rw [h.closed] at d
  unfold save
  apply skip op
  apply d.map Iff.rfl
  intro v _ out
  have lev := ch.level
  have p : (e+45).toNat = e.toNat+45 := FundObservation.pos room 45
  have q : (e+160).toNat = e.toNat+160 := FundObservation.pos room 160
  refine ⟨⟨ch.write.data.fits,?_⟩,FundDecisionData.fraction out (by omega),out.quo,?_,
    by rw [← lev];exact out.level,out.quiet.trans ch.write.quiet⟩
  · intro i hi
    rw [ch.len] at hi
    have atByte : (e+45+UInt64.ofNat i).toNat = (e+45).toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    rw [out.keep _ (by rw [lev];omega) (by unfold inSpanNat;omega),ch.write.data.data]
  · intro j lo b c
    exact (out.keep j (by rw [lev];exact lo) c).trans (ch.frame _ b)

end Program.FundDecisionWrite
