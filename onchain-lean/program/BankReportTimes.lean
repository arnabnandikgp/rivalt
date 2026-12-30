import BankReportMeta

namespace Program.BankReportTimes
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankActivationClock FundReportInput FundReportOrder
variable {market state risk fund prev : Raw} {ix : Bytes} {st i clk : Ptr}
    (h : Inputs s mp st ap fp xp i clk market state risk fund prev ix c)

def recent (c : RiskWire.Clock) (risk fund : Raw) (ix : Bytes) : Option Ptr :=
  letI : Decidable (FundReportTime.Recent c risk fund ix) := by
    unfold FundReportTime.Recent;dsimp only;infer_instance
  if FundReportTime.Recent c risk fund ix then none else some 6030

def ordered (prev : Raw) (ix : Bytes) : Option Ptr :=
  letI : Decidable (Ordered prev ix) := by unfold Ordered;infer_instance
  if Ordered prev ix then none else some 6031

include h

theorem fresh (ready : FundContext.Ready risk fund prev) :
    FundReportTime.times ap fp i (s.readU64 (clk+32)) (s.readU64 clk) (FundContext.stop s ap) s =
      response s (recent c risk fund ix) := by
  letI : Decidable (FundReportTime.Recent c risk fund ix) := by
    unfold FundReportTime.Recent;dsimp only;infer_instance
  unfold recent
  apply BankReportGate.single (FundReportTime.checked h ready s)
  simp only [FundReportTime.times,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,
    FundContext.mark h.data.fund h.data.fundSize h.count,FundContext.seconds h.data.fund h.data.fundSize]
  exact ⟨_,rfl⟩

theorem sequence :
    order i xp (s.readU64 (i+24)) (s.readU64 (i+32)) s = response s (ordered prev ix) := by
  letI : Decidable (Ordered prev ix) := by unfold Ordered;infer_instance
  unfold ordered
  apply BankReportGate.single (FundReportOrder.checked h s)
  have dig : Create.nonzero (xp+118) s = .ok (decide (Wire.read prev.data 118 32 ≠ 0)) s :=
    nonzero h.data.acc 118 (by rw [h.data.accSize];decide)
  simp only [order,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,dig]
  exact ⟨_,rfl⟩

end Program.BankReportTimes
