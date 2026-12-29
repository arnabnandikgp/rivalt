import BankFundTrace

namespace Program.BankFundIntegral
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankTrace BankAdminAttempt
variable {s t u v : SvmState} {p q d mp ap fp xp pid : Ptr}

theorem through (x start time period out code : Ptr) :
    Silent (Fund.throughTime x start time period out code) := by
  unfold Fund.throughTime
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  split
  · apply BankTrace.bind (fun _ => rfl)
    intro
    apply BankTrace.bind (require _ _)
    exact fun _ _ => rfl
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 3
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankWideTrace.absolute _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact fun _ => rfl

theorem increment (k e period cap : Ptr) : Silent (Fund.increment k e period cap) := by
  unfold Fund.increment
  iterate 4
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (BankWideTrace.absolute _ _)
  intro
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  split
  · iterate 2
      apply BankTrace.bind (fun _ => rfl)
      intro
    iterate 4
      apply BankTrace.bind (fun _ => rfl)
      intro
    exact BankWideTrace.divide _ _ _ _ _ _
  iterate 4
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankWideTrace.divide _ _ _ _ _ _

theorem reason (k stop period covered : Ptr) : Silent (Fund.reason k stop period covered) := by
  unfold Fund.reason
  split
  · exact fun _ => rfl
  iterate 4
    apply BankTrace.bind (fun _ => rfl)
    intro
  split <;> exact fun _ => rfl

theorem mark (f : Ptr) : Silent (Fund.mark f) := by
  unfold Fund.mark
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  exact fun _ => rfl

theorem decide (fp xp stop now e : Ptr) : Silent (Fund.decideEpoch fp xp stop now e) := by
  unfold Fund.decideEpoch
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (mark _)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (through _ _ _ _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (reason _ _ _ _)
  intro
  iterate 11
    apply BankTrace.bind (fun _ => rfl)
    intro
  split
  · exact increment _ _ _ _
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact fun _ => rfl

end Program.BankFundIntegral
