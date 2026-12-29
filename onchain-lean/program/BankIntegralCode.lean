import BankFundOutcome

namespace Program.BankIntegralCode
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

theorem through (x start time period out code : Ptr) :
    Only code (Fund.throughTime x start time period out code) := by
  unfold Fund.throughTime
  iterate 2
    apply BankFundOutcome.bind
    · intro _ _ _ bad; contradiction
    intro
  split
  · apply BankFundOutcome.bind
    · intro _ _ _ bad; contradiction
    intro
    apply BankFundOutcome.bind (gate _ _)
    intro _ _ _ _ bad
    contradiction
  iterate 2
    apply BankFundOutcome.bind
    · intro _ _ _ bad; contradiction
    intro
  apply BankFundOutcome.bind (gate _ _)
  intro
  iterate 3
    apply BankFundOutcome.bind
    · intro _ _ _ bad; contradiction
    intro
  apply BankFundOutcome.bind
  · unfold Wide.abs
    apply BankFundOutcome.bind
    · intro _ _ _ bad; contradiction
    intro
    split <;> intro _ _ _ bad <;> contradiction
  intro
  apply BankFundOutcome.bind
  · intro _ _ _ bad; contradiction
  intro
  apply BankFundOutcome.bind (gate _ _)
  intro _ _ _ _ bad
  contradiction

theorem index (ap ev : Ptr) : Only 6032 (FundIndex.update ap ev) := by
  unfold FundIndex.update
  iterate 3
    apply BankFundOutcome.bind
    · intro _ _ _ bad; contradiction
    intro
  exact gate _ _

theorem counter (ap old endWord ev : Ptr) : Only 6010 (FundRisk.update ap old endWord ev) := by
  unfold FundRisk.update
  apply BankFundOutcome.bind
  · intro _ _ _ bad; contradiction
  intro
  apply BankFundOutcome.bind
  · intro s c t bad
    rw [OwnerProof.bumpStep] at bad
    split at bad <;> cases bad
    rfl
  intro _ _ _ _ bad
  contradiction

end Program.BankIntegralCode
