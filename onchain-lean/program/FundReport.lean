import FundReportOrder

namespace Program.FundReport
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundSpec FundingWire FundContext FundReportInput FundReportOrder

def tail (a f i x now slot endTime : Ptr) : SolanaM Unit := do
  let seen ← loadU64 i 24
  let time ← loadU64 i 32
  let published ← loadU64 a 119
  let pubTime ← loadU64 a 127
  let k ← Fund.mark f
  SolanaM.require (Fund.fresh seen time slot now 800 120 &&
    Fund.fresh published pubTime slot now 4000 600 && Fund.fresh published pubTime seen time 800 120 &&
    time >= endTime-(← Fund.seconds f) && !(Fund.signedLess time (← loadU64 k 72)) &&
    seen >= (← loadU64 k 80)) 6030
  order i x seen time

def staged (m st a f x i clk : Ptr) : SolanaM Unit := do
  let now ← loadU64 clk 32
  let slot ← loadU64 clk 0
  let seq ← loadU64 a 111
  metadata m st a f i seq
  let endTime ← loadU64 a 205
  timeCheck now endTime
  Fund.context a f x
  tail a f i x now slot endTime

theorem parts (m st a f x i clk : Ptr) :
    Fund.report m st a f x i clk = staged m st a f x i clk := by
  simp only [staged,metadata,timeCheck,tail,order,GovernRole.assoc]
  rfl

theorem load (s : SvmState) (p n : Ptr) (k : UInt64 → SolanaM Unit) :
    (loadU64 p n >>= k) s = k (s.readU64 (p+n)) s := rfl

theorem chain {s t : SvmState} {op : SolanaM Unit} {P : Prop} (k : Unit → SolanaM Unit)
    (first : ∀ u, op s = .ok () u ↔ P ∧ u = s) :
    (op >>= k) s = .ok () t ↔ P ∧ k () s = .ok () t := by
  rw [bind_ok_iff,OwnerContext.one]
  simp only [first]
  grind

theorem last (s : SvmState) (a f i x now slot endTime : Ptr) :
    tail a f i x now slot endTime s = (do
      FundReportTime.times a f i now slot endTime
      order i x (s.readU64 (i+24)) (s.readU64 (i+32))) s := by
  simp only [tail,FundReportTime.times,GovernRole.assoc,load]

variable {s : SvmState} {m st a f x i clk : Ptr} {market state risk fund acc : Raw}
    {ix : Bytes} {c : RiskWire.Clock}

theorem checked (h : Inputs s m st a f x i clk market state risk fund acc ix c) (t : SvmState) :
    Fund.report m st a f x i clk s = .ok () t ↔ Ready risk fund acc ∧ Current market state risk ∧
      report c risk fund acc ix = true ∧ t = s := by
  rw [parts]
  simp only [staged,load,UInt64.add_zero]
  have time := FundReportOrder.deadline h
  unfold stop at time
  rw [chain _ (FundReportInput.checked h),load,chain _ time,chain _ (FundContext.checked h.data)]
  by_cases valid : Ready risk fund acc
  · have recent := FundReportTime.checked h valid
    unfold stop at recent
    rw [last,chain _ recent,FundReportOrder.checked h,host _ _ _ _ _ valid.1]
    grind
  · simp [valid]

end Program.FundReport
