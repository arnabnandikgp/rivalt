import FundClose

namespace Program.FundCloseInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk FundEvent FundEventBody FundLedger FundClose

structure Input (s : SvmState) (mp ap fp xp : Ptr) (m a f x : Raw)
    (c : RiskWire.Clock) : Prop where
  data : FundContext.Images s ap fp xp a f x
  market : BytesAt s mp m.data
  ms : m.data.length = 83
  cfg : FundConfig.Valid f
  count : Wire.read f.data 63 4 ≤ 32
  mh : s.stackSp.toNat ≤ mp.toNat
  ah : s.stackSp.toNat ≤ ap.toNat
  sep : ap.toNat+243 ≤ fp.toNat
  last : fp.toNat+283 ≤ xp.toNat
  room : 432 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  align : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = c.slot
  time : s.unixTimestamp.toBitVec.toInt = c.time

abbrev clk (s : SvmState) := FundSampleRoute.ptr s
abbrev stamp (s : SvmState) := FundSampleRoute.stamped s
abbrev buf (s : SvmState) := clk s - 256
abbrev alloc (s : SvmState) := {stamp s with stackSp := buf s}
abbrev now (s : SvmState) := (stamp s).readU64 (clk s+32)
abbrev stop (s : SvmState) (ap : Ptr) := FundContext.stop (stamp s) ap

variable {s : SvmState} {mp ap fp xp : Ptr} {m a f x : Raw} {c : RiskWire.Clock}
    (h : Input s mp ap fp xp m a f x c)

include h in
theorem space :
    (clk s).toNat+40 = s.stackSp.toNat ∧ (buf s).toNat+256 = (clk s).toNat ∧
      136 ≤ (buf s).toNat ∧ Layout (buf s) ap fp xp := by
  have := h.room
  have := h.ah
  have pos : (clk s).toNat+40 = s.stackSp.toNat := by
    rw [clk,FundSampleRoute.ptr,u64_sub_toNat_noWrap (by change 40 ≤ _;omega),
      show (40:Ptr).toNat = 40 by rfl];omega
  have endPos : (buf s).toNat+256 = (clk s).toNat := by
    rw [buf,u64_sub_toNat_noWrap (by change 256 ≤ _;omega),
      show (256:Ptr).toNat = 256 by rfl];omega
  exact ⟨pos,endPos,by omega,by omega,h.sep,h.last⟩

include h in
theorem read :
    getClock (clk s) (FundSampleRoute.start s) = .ok 0 (stamp s) ∧
    ObserveTime.Reading (FundSampleRoute.start s) (stamp s) (clk s) c := by
  have pos := (space h).1
  have := h.room
  have := h.below
  have := h.align
  have := s.stackSp.toNat_lt
  exact ObserveTime.read ⟨by rw [Ne,← UInt64.toNat_inj,UInt64.toNat_zero];omega,
    by omega,by omega,by omega⟩ h.slot h.time

include h in
theorem stamped : FundContext.Images (stamp s) ap fp xp a f x ∧
    BytesAt (stamp s) mp m.data := by
  have pos := (space h).1
  have := h.ah
  have := h.mh
  have := h.sep
  have := h.last
  have rd := (read h).2
  have keep (j : Ptr) (hi : s.stackSp.toNat ≤ j.toNat) :
      (stamp s).mem j = s.mem j := rd.keep j (by omega)
  have im := h.data
  refine ⟨⟨move im.risk ?_,move im.fund ?_,move im.acc ?_,im.riskSize,im.fundSize,im.accSize⟩,
    move h.market ?_⟩
  all_goals exact fun j lo _ => keep j (by omega)

end Program.FundCloseInput
