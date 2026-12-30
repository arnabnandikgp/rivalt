import FundReportInput

namespace Program.FundReportTime
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundSpec FundingWire FundContext FundReportInput

def times (a f i now slot endTime : Ptr) : SolanaM Unit := do
  let seen ← loadU64 i 24
  let time ← loadU64 i 32
  let published ← loadU64 a 119
  let pubTime ← loadU64 a 127
  let k ← Fund.mark f
  SolanaM.require (Fund.fresh seen time slot now 800 120 &&
    Fund.fresh published pubTime slot now 4000 600 && Fund.fresh published pubTime seen time 800 120 &&
    time >= endTime-(← Fund.seconds f) && !(Fund.signedLess time (← loadU64 k 72)) &&
    seen >= (← loadU64 k 80)) 6030

def Recent (c : RiskWire.Clock) (a f : Raw) (ix : Bytes) :=
  let observed : RiskWire.Clock := ⟨Wire.read ix 24 8,RiskWire.signed ix 32 8⟩
  let published := Wire.read a.data 119 8
  let time := int a 127 8
  publication observed.slot observed.time c = true ∧
  Observation.recent c published time = true ∧ publication published time observed = true ∧
  start a f ≤ observed.time ∧ int f (offset f+72) 8 ≤ observed.time ∧
  Wire.read f.data (offset f+80) 8 ≤ observed.slot

theorem within (seen time slot now published pubTime beginTime lastTime lastSlot : Ptr)
    (nonneg : now.toNat < 2^63) :
    (Fund.fresh seen time slot now 800 120 && Fund.fresh published pubTime slot now 4000 600 &&
      Fund.fresh published pubTime seen time 800 120 && time >= beginTime &&
      !(Fund.signedLess time lastTime) && seen >= lastSlot) = true ↔
    publication seen.toNat time.toBitVec.toInt (FundFresh.clock slot now) = true ∧
    Observation.recent (FundFresh.clock slot now) published.toNat pubTime.toBitVec.toInt = true ∧
    publication published.toNat pubTime.toBitVec.toInt (FundFresh.clock seen time) = true ∧
    (beginTime.toNat : Int) ≤ time.toBitVec.toInt ∧ lastTime.toBitVec.toInt ≤ time.toBitVec.toInt ∧
    lastSlot.toNat ≤ seen.toNat := by
  rw [Bool.and_eq_true,Bool.and_eq_true,Bool.and_eq_true,FundFresh.reports _ _ _ _ _ _ nonneg]
  have enough : publication seen.toNat time.toBitVec.toInt (FundFresh.clock slot now) = true →
      time.toNat < 2^63 := by
    simp only [publication,Bool.and_eq_true,decide_eq_true_eq,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
    have := time.toNat_lt
    omega
  have signed : (!Fund.signedLess time lastTime) = true ↔ lastTime.toBitVec.toInt ≤ time.toBitVec.toInt := by
    rw [Bool.not_eq_true',← Bool.not_eq_true,FundFresh.less];omega
  rw [signed,decide_eq_true_eq,decide_eq_true_eq,ge_iff_le,ge_iff_le,UInt64.le_iff_toNat_le,
    UInt64.le_iff_toNat_le]
  by_cases yes : publication seen.toNat time.toBitVec.toInt (FundFresh.clock slot now) = true
  · have pos := enough yes
    have eq : time.toBitVec.toInt = (time.toNat : Int) := by
      rw [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec];omega
    simp [eq,and_assoc]
  · simp [yes]

variable {s : SvmState} {m st a f x i clk : Ptr} {market state risk fund acc : Raw}
    {ix : Bytes} {c : RiskWire.Clock}

theorem checked (h : Inputs s m st a f x i clk market state risk fund acc ix c)
    (ready : Ready risk fund acc) (t : SvmState) :
    times a f i (s.readU64 (clk+32)) (s.readU64 clk) (stop s a) s = .ok () t ↔
    Recent c risk fund ix ∧ t = s := by
  have no := h.positive
  have nt := h.clock.now
  have pos : (s.readU64 (clk+32)).toNat < 2^63 := by
    have := (s.readU64 (clk+32)).toNat_lt
    rw [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec] at nt;omega
  have clkEq : FundFresh.clock (s.readU64 clk) (s.readU64 (clk+32)) = c := by
    simp only [FundFresh.clock,h.clock.slot,h.clock.now]
  have ni := h.size
  have nr := h.data.riskSize
  have nf := h.data.fundSize
  have count := h.count
  have bound : offset fund ≤ 195 := by unfold offset;omega
  have obs : (s.readU64 (i+24)).toNat = Wire.read ix 24 8 := read64 h.instruction 24 (by omega)
  have time : (s.readU64 (i+32)).toBitVec.toInt = RiskWire.signed ix 32 8 :=
    OwnerDelegate.signedRead (read64 h.instruction 32 (by omega))
  have pub : (s.readU64 (a+119)).toNat = Wire.read risk.data 119 8 := read64 h.data.risk 119 (by omega)
  have tm : (s.readU64 (a+127)).toBitVec.toInt = int risk 127 8 :=
    OwnerDelegate.signedRead (read64 h.data.risk 127 (by omega))
  have last : (s.readU64 (f+UInt64.ofNat (offset fund+72))).toBitVec.toInt =
      int fund (offset fund+72) 8 := OwnerDelegate.signedRead (read64 h.data.fund _ (by omega))
  have sl : (s.readU64 (f+UInt64.ofNat (offset fund+80))).toNat =
      Wire.read fund.data (offset fund+80) 8 := read64 h.data.fund _ (by omega)
  rw [UInt64.ofNat_add,← UInt64.add_assoc] at last sl
  rw [show UInt64.ofNat 72 = 72 by rfl] at last
  rw [show UInt64.ofNat 80 = 80 by rfl] at sl
  simp only [times,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,mark h.data.fund nf count,seconds h.data.fund nf]
  rw [require_ok_iff,within _ _ _ _ _ _ _ _ _ pos,clkEq,(h.data.window ready).1]
  simp only [Recent,FundFresh.clock,obs,time,pub,tm,last,sl]

end Program.FundReportTime
