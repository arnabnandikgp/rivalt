import BankWideTrace

namespace Program.BankFundTrace
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankTrace BankAdminAttempt
variable {s t u v : SvmState} {p q d mp ap fp xp pid : Ptr}

theorem domain (d pid : Ptr) : Silent (Create.domainRecord d pid) := by
  unfold Create.domainRecord
  apply BankTrace.bind (BankAdminCheck.header _ _ _ _ _)
  intro
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankAdminCheck.address _ _ _ _ _

theorem market (mp pid : Ptr) : Silent (Create.marketRecord mp pid) := by
  unfold Create.marketRecord
  apply BankTrace.bind (BankAdminCheck.header _ _ _ _ _)
  intro
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankAdminCheck.address _ _ _ _ _

theorem snapshot (d mp ap pid : Ptr) : Silent (Fund.snapshot d mp ap pid) := by
  unfold Fund.snapshot
  apply BankTrace.bind (BankAdminCheck.header _ _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 3
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 7
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankAdminCheck.address _ _ _ _ _

theorem accounts (mp fp xp pid : Ptr) : Silent (Fund.accounts mp fp xp pid) := by
  unfold Fund.accounts
  apply BankTrace.bind (BankAdminCheck.header _ _ _ _ _)
  intro
  apply BankTrace.bind (BankAdminCheck.header _ _ _ _ _)
  intro
  apply BankTrace.bind (writable _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankAdminCheck.address _ _ _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankAdminCheck.address _ _ _ _ _

theorem context (ap fp xp : Ptr) : Silent (Fund.context ap fp xp) := by
  unfold Fund.context
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 3
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact require _ _

theorem admission (x : FundFinalAdmission.Slots) : Silent (FundFinalAdmission.admit x) := by
  unfold FundFinalAdmission.admit FundFinalAdmission.marketOp FundFinalAdmission.writes
  simp only [GovernRole.assoc]
  apply BankTrace.bind (domain _ _)
  intro
  apply BankTrace.bind (market _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (snapshot _ _ _ _)
  intro
  apply BankTrace.bind (accounts _ _ _ _)
  intro
  apply BankTrace.bind (writable _ _)
  intro
  exact writable _ _

end Program.BankFundTrace
