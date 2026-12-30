import BankReportTimes

namespace Program.BankReportCode
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankActivationClock FundReportInput FundReportOrder
variable {market state risk fund prev : Raw} {ix : Bytes} {st i clk : Ptr}
    (h : Inputs s mp st ap fp xp i clk market state risk fund prev ix c)
open BankReportTimes

def expected (c : RiskWire.Clock) (market state risk fund prev : Raw) (ix : Bytes) : Option Ptr :=
  (BankReportMeta.expected market state risk fund ix).or
    ((if c.time < int risk 205 8 then (none : Option Ptr) else some 6019).or
      ((BankFundContext.context risk fund prev).or
        ((recent c risk fund ix).or (ordered prev ix))))

include h in
theorem report : Fund.report mp st ap fp xp i clk s =
    response s (expected c market state risk fund prev ix) := by
  rw [FundReport.parts]
  simp only [FundReport.staged,FundReport.load,UInt64.add_zero]
  unfold expected
  apply BankReportGate.combine (BankReportMeta.check h)
  intro _
  rw [FundReport.load]
  have stamp := FundReportOrder.deadline h s
  unfold Before FundContext.stop at stamp
  apply BankReportGate.combine (BankReportGate.single (code := 6019) stamp ⟨_,rfl⟩)
  intro _
  apply BankReportGate.combine (BankFundContext.check h.data)
  intro ctx
  have ready : FundContext.Ready risk fund prev := by
    have ok : Fund.context ap fp xp s = .ok () s := by rw [BankFundContext.check h.data,ctx];rfl
    exact ((FundContext.checked h.data s).mp ok).1
  rw [FundReport.last]
  apply BankReportGate.combine (fresh h ready)
  exact fun _ => sequence h

end Program.BankReportCode
