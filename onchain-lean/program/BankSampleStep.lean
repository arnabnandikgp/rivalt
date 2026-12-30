import BankSamplePrice

namespace Program.BankSampleStep
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Epoch FundSampleData FundSampleFrame FundSampleHost FundSampleFinish FundBuffer FundSampleSpace
open FundSampleStage BankGuarded
variable {rp i clk : Ptr} {rep risk fund prev : Raw} {ix : Bytes} {price : Quotient}
    (h : FundSampleSpace.Input s rp mp ap fp xp i clk rep m risk fund prev ix c)

def expected (c : RiskWire.Clock) (m state risk fund prev : Raw) (ix : Bytes) :=
  (BankReportCode.expected c m state risk fund prev ix).or
    (BankSamplePrice.expected c risk fund prev ix)

theorem run {state : Raw} {st : Ptr}
    (inp : FundSampleTransition.Inputs s rp mp st ap fp xp i clk rep m state risk fund prev ix c) :
    outcome (FundSampleTransition.step rp mp st ap fp xp i clk s) =
      expected c m state risk fund prev ix := by
  have d := inp.data
  have rd : FundReportInput.Inputs s mp st ap fp xp i clk m state risk fund prev ix c :=
    ⟨⟨d.riskImage.image,d.fundImage.image,d.acc.image,d.lenA,d.lenF,d.lenX⟩,d.market.image,
     inp.status,d.instruction.image,d.lenM,inp.statusSize,d.lenI,inp.count,inp.clock,inp.positive⟩
  have result := BankReportCode.report rd
  unfold FundSampleTransition.step expected
  simp only [Bind.bind,SolanaM.bind,result]
  cases decision : BankReportCode.expected c m state risk fund prev ix with
  | some => rfl
  | none =>
    rw [decision] at result
    have ready := ((FundReport.checked rd s).mp result).1
    have input : FundSampleSpace.Input s rp mp ap fp xp i clk rep m risk fund prev ix c :=
      ⟨d,inp.pointers,inp.clock,inp.top,inp.size,inp.room,inp.positive,ready⟩
    exact BankSamplePrice.run input

end Program.BankSampleStep
