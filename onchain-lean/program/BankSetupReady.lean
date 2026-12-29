import BankSetupState

namespace Program.BankSetupReady
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open ObserveTerms ObserveFundHost
variable {n : Ptr} {ix : Bytes} {b k : UInt8} {e : Env} {r fund prev st : Raw}
open BankSetupState

variable (h : Initial e ix n r fund prev)
include h

theorem duration : (config fund).seconds = (ObserveTerms.period ix).toNat := by
  rw [h.schedule,ObserveFundHost.duration,Epoch.schedule]
  split <;> rfl

theorem window :
    (config fund).seconds ≤ int r 205 8 ∧
    FundContext.start r fund ≤ e.clock.time ∧ e.clock.time < int r 205 8 ∧
    int r 205 8 = (e.clock.time.toNat / (config fund).seconds + 1) * (config fund).seconds := by
  have pos : 0 < (period ix).toNat := by rw [ObserveFundHost.duration];split <;> decide
  obtain ⟨later,span,align⟩ := Observation.boundary e.clock.time.toNat _ pos
  have min : (period ix).toNat ≤ Observation.nextTime e.clock.time.toNat (period ix).toNat := by
    rw [align,Nat.add_mul,Nat.one_mul];omega
  have lo := h.clock
  simp only [FundContext.start,h.stop,deadline,duration h]
  exact ⟨by omega,by omega,by omega,by rw [align];simp⟩

theorem ready : FundContext.Ready r fund prev := by
  refine ⟨h.accEpoch.trans h.riskEpoch.symm,(window h).1,?_⟩
  rw [h.zeroIndex];decide

theorem first :
    BankEpochReports.Reports (config fund) (int r 205 8) prev [] := by
  apply BankEpochReports.Reports.empty
  rw [h.window]

end Program.BankSetupReady
