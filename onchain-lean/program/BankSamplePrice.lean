import BankSamplePlan

namespace Program.BankSamplePrice
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Epoch FundSampleData FundSampleFrame FundSampleHost FundSampleFinish FundBuffer FundSampleSpace
open FundSampleStage BankGuarded
variable {rp i clk : Ptr} {rep risk fund prev : Raw} {ix : Bytes} {price : Quotient}
    (h : FundSampleSpace.Input s rp mp ap fp xp i clk rep m risk fund prev ix c)

def expected (c : RiskWire.Clock) (risk fund prev : Raw) (ix : Bytes) : Option Ptr :=
  match premium (FundFields.decodeDepth risk fund ix) with
  | none => some 6029
  | some _ => BankSamplePlan.expected c risk fund prev

include h in
theorem run : outcome (Fund.sample rp mp ap fp xp i clk s) = expected c risk fund prev ix := by
  rw [FundSample.parts]
  unfold FundSample.staged expected
  apply BankGateCode.read (show stackAlloc 80 s = .ok (buf s) (alloc s) from rfl)
  cases rate : premium (FundFields.decodeDepth risk fund ix) with
  | none =>
    obtain ⟨_,bad⟩ := BankPremiumCode.refused h.read h.region rate
    simp only [Bind.bind,SolanaM.bind,bad];rfl
  | some z =>
    obtain ⟨v,op,valid⟩ := FundPremium.complete h.read h.region rate
    obtain ⟨time,st⟩ := save h valid
    apply BankGateCode.read op
    rw [FundReport.load,FundReport.load,UInt64.add_zero,FundSample.store]
    exact BankSamplePlan.run h st time rate

end Program.BankSamplePrice
