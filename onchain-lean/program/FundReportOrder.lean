import FundReportTime

namespace Program.FundReportOrder
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundSpec FundingWire FundContext FundReportInput

def order (i x seen time : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 i 8) == (← loadU64 x 42) &&
    (← loadU64 i 16) == (← loadU64 x 50) &&
    (!(← Create.nonzero (x+118)) || (seen > (← loadU64 x 102) &&
      Fund.signedLess (← loadU64 x 110) time))) 6031

def Ordered (acc : Raw) (ix : Bytes) :=
  Wire.read ix 8 8 = Wire.read acc.data 42 8 ∧ Wire.read ix 16 8 = Wire.read acc.data 50 8 ∧
    (Wire.read acc.data 118 32 = 0 ∨ (Wire.read acc.data 102 8 < Wire.read ix 24 8 ∧
      int acc 110 8 < RiskWire.signed ix 32 8))

variable {s : SvmState} {m st a f x i clk : Ptr} {market state risk fund acc : Raw}
    {ix : Bytes} {c : RiskWire.Clock}

theorem checked (h : Inputs s m st a f x i clk market state risk fund acc ix c) (t : SvmState) :
    order i x (s.readU64 (i+24)) (s.readU64 (i+32)) s = .ok () t ↔ Ordered acc ix ∧ t = s := by
  have b := h.instruction
  have y := h.data.acc
  have len := h.size
  have n := h.data.accSize
  have epoch : (s.readU64 (i+8)).toNat = Wire.read ix 8 8 := read64 b 8 (by omega)
  have seq : (s.readU64 (i+16)).toNat = Wire.read ix 16 8 := read64 b 16 (by omega)
  have seen : (s.readU64 (i+24)).toNat = Wire.read ix 24 8 := read64 b 24 (by omega)
  have time : (s.readU64 (i+32)).toBitVec.toInt = RiskWire.signed ix 32 8 :=
    OwnerDelegate.signedRead (read64 b 32 (by omega))
  have prior : (s.readU64 (x+42)).toNat = Wire.read acc.data 42 8 := read64 y 42 (by omega)
  have num : (s.readU64 (x+50)).toNat = Wire.read acc.data 50 8 := read64 y 50 (by omega)
  have slot : (s.readU64 (x+102)).toNat = Wire.read acc.data 102 8 := read64 y 102 (by omega)
  have last : (s.readU64 (x+110)).toBitVec.toInt = int acc 110 8 :=
    OwnerDelegate.signedRead (read64 y 110 (by omega))
  have dig : Create.nonzero (x+118) s = .ok (decide (Wire.read acc.data 118 32 ≠ 0)) s :=
    nonzero y 118 (by omega)
  simp only [order,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,dig]
  rw [require_ok_iff]
  simp only [Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,decide_eq_true_eq,FundFresh.less,
    ← UInt64.toNat_inj,gt_iff_lt,UInt64.lt_iff_toNat_lt,epoch,seq,seen,time,prior,num,slot,last,Ordered]
  simp [and_assoc]

def Before (c : RiskWire.Clock) (risk : Raw) := c.time < int risk 205 8

def timeCheck (now endTime : Ptr) : SolanaM Unit :=
  SolanaM.require (Fund.signedLess now endTime) 6019

theorem deadline (h : Inputs s m st a f x i clk market state risk fund acc ix c) (t : SvmState) :
    timeCheck (s.readU64 (clk+32)) (stop s a) s = .ok () t ↔ Before c risk ∧ t = s := by
  rw [timeCheck,require_ok_iff,FundFresh.less,h.clock.now,h.data.stopTime];rfl

theorem host (a f x : Raw) (c : RiskWire.Clock) (ix : Bytes)
    (epoch : word x 42 = word a 197) :
    report c a f x ix = true ↔
      Metadata a f ix ∧ Before c a ∧ FundReportTime.Recent c a f ix ∧ Ordered x ix := by
  have eq := congrArg UInt64.toNat epoch
  simp only [word,UInt64.toNat_ofNat'] at eq
  have le1 : Wire.read x.data 42 8 < 2^64 := OwnerDelegate.readBound _ _ _
  have le2 : Wire.read a.data 197 8 < 2^64 := OwnerDelegate.readBound _ _ _
  rw [Nat.mod_eq_of_lt le1,Nat.mod_eq_of_lt le2] at eq
  simp only [report,Metadata,Before,FundReportTime.Recent,Ordered,start,eq,Bool.and_eq_true,
    Bool.or_eq_true,decide_eq_true_eq,beq_iff_eq,bne_iff_ne]
  grind

end Program.FundReportOrder
