import FundDecisionWrite

namespace Program.FundEpochContext
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk

def tmp (s : SvmState) := s.stackSp-24
def alloc (s : SvmState) := {s with stackSp := tmp s}
def ptr (fp : Ptr) (f : Raw) := fp+UInt64.ofNat (offset f)

structure Input (s : SvmState) (fp xp stop now e : Ptr) (a f x : Raw) (c : RiskWire.Clock) : Prop where
  config : FundConfig.Valid f
  fund : BytesAt s fp f.data
  acc : BytesAt s xp x.data
  fs : f.data.length = 283
  xs : x.data.length = 150
  count : Wire.read f.data 63 4 ≤ 32
  room : 136 ≤ s.stackSp.toNat
  above : s.stackSp.toNat ≤ e.toNat
  high : e.toNat+240 ≤ fp.toNat
  last : e.toNat+240 ≤ xp.toNat
  time : now.toBitVec.toInt = c.time
  window : FundInterval.Timing (FundContext.period f) (stop-FundContext.period f) stop
    (FundingWire.config f) (FundContext.start a f) (int a 205 8)

variable {s t : SvmState} {fp xp stop now e : Ptr} {a f x : Raw} {c : RiskWire.Clock}
    {y : Int × Nat} (h : Input s fp xp stop now e a f x c)

include h in
theorem pos : (tmp s).toNat+24 = s.stackSp.toNat := by
  have := h.room
  rw [tmp,u64_sub_toNat_noWrap (by change 24 ≤ _;omega),show (24:Ptr).toNat = 24 by rfl];omega

include h in
theorem place : FundWeight.Place (alloc s) xp (tmp s) := by
  have := pos h
  have := h.room
  have := h.above
  have := h.last
  exact ⟨by change 32 ≤ (tmp s).toNat;omega,Nat.le_refl _,by omega⟩

include h in
theorem previous : FundIntegral.Previous (alloc s) xp (acc x) :=
  FundIntegral.previous ⟨h.acc.fits,h.acc.data⟩ h.xs

include h in
theorem stamp :
    (now < 0x8000000000000000 && now >= stop) = true ↔ int a 205 8 ≤ c.time := by
  have time := h.time
  have hi := h.window.upper
  have n := now.toNat_lt
  rw [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec] at time
  simp only [Bool.and_eq_true,decide_eq_true_eq,ge_iff_le,UInt64.lt_iff_toNat_lt,
    UInt64.le_iff_toNat_le,show (0x8000000000000000:Ptr).toNat = 2^63 by rfl]
  omega

include h in
theorem unchanged (out : FundIntegral.Result (alloc s) t (tmp s) y) :
    FundSampleSpace.Frame s t ∧ 80 ≤ t.stackSp.toNat := by
  have size := pos h
  have room := h.room
  have level : t.stackSp = tmp s ∨ t.stackSp = tmp s-32 := out.level
  have bound : (tmp s-32).toNat+32 = (tmp s).toNat := by
    rw [u64_sub_toNat_noWrap (by change 32 ≤ _;omega),show (32:Ptr).toNat = 32 by rfl];omega
  refine ⟨⟨?_,by rcases level with h|h <;> rw [h] <;> omega,out.quiet⟩,
    by rcases level with h|h <;> rw [h] <;> omega⟩
  intro j hi
  exact out.keep j (by change (tmp s).toNat ≤ _;omega) (by unfold inSpanNat;omega)

include h in
theorem cap :
    (s.readU16 (fp+51)).toNat = (config f).cap := by
  rw [FundConfig.cap]
  exact OwnerRead.read16 h.fund 51 (by rw [h.fs];decide)

include h in
theorem closing : stop.toNat = close a := by rw [close,← h.window.upper];simp

include h in
theorem history (out : FundIntegral.Result (alloc s) t (tmp s) y)
    (observed : Integrated a f x y) (time : int a 205 8 ≤ c.time) :
    FundDecisionWrite.Input t e (ptr fp f) (tmp s) (s.readU16 (fp+51))
      (t.readU32 (tmp s+16)) stop now a f y := by
  obtain ⟨fr,room⟩ := unchanged h out
  have sp := fr.level
  have below := h.above
  have high := h.high
  have size := pos h
  have top := s.stackSp.toNat_lt
  have cfg := fr.source (show FundBuffer.Source s fp f.data from ⟨h.fund,by omega⟩)
  have count := h.count
  have enough : offset f+88 ≤ f.data.length := by rw [h.fs];unfold offset;omega
  have bound := cfg.image.fits
  have p : (ptr fp f).toNat = fp.toNat+offset f :=
    u64_add_ofNat_toNat_noWrap (k := offset f) (by omega)
  have data := WideMemory.bytes t (tmp s) (by unfold Fits;omega)
  rw [out.integral] at data
  obtain ⟨mag,len⟩ := FundInterval.bound observed
  have hi := h.window.upper
  exact ⟨h.config,cap h,out.covered,data,by omega,room,by omega,by omega,
    (cfg.part (offset f) 72 (by omega)).image,by simp [field];omega,
    FundSigned.decode cfg.image _ (by omega),len,mag,closing h,h.window.range,
    (FundSampleGuard.unsigned h.time (by omega)).2⟩

end Program.FundEpochContext
