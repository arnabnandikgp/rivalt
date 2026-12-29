import BankSampleDecision

namespace Program.BankSampleTrace
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundSampleAdmission FundSampleRoute
open GovernInput GovernLookup BankObserved BankOriginal OwnerScratch GovernCheck
variable {s t u v : SvmState} {p q len pid mp fp xp : Ptr} {xs ys : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {post : Raw} {log : Bytes}
open BankSampleForm
open BankSampleRuntime
open BankSampleLink
open BankSampleDecision BankTrace BankAdminAttempt

theorem admission (x : Slots) : Silent (FundSampleAdmission.admit x) := by
  unfold FundSampleAdmission.admit
  apply BankTrace.bind (BankFundTrace.domain _ _)
  intro
  apply BankTrace.bind (BankActiveQuiet.market _ _ _ _ _)
  intro
  apply BankTrace.bind (BankFundTrace.snapshot _ _ _ _)
  intro
  exact BankFundTrace.accounts _ _ _ _

theorem reporter (x : Slots) (clk : Ptr) : Silent (signer x clk) := by
  unfold signer Fund.reporter
  apply BankTrace.bind (original _ _)
  intro
  apply BankTrace.bind (signature _ _)
  intro
  apply BankTrace.bind (BankAdminCheck.header _ _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 8
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankAdminCheck.address _ _ _ _ _)
  intro
  iterate 6
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact require _ _

theorem report (m st a f x ix clk : Ptr) : Silent (Fund.report m st a f x ix clk) := by
  unfold Fund.report
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankObservationApproval.compareKeys _ _)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (BankObservationApproval.compareKeys _ _)
  intro
  iterate 6
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (BankFundTrace.context _ _ _)
  intro
  iterate 4
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankFundIntegral.mark _)
  intro
  iterate 3
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 7
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact require _ _

theorem deviation (tmp mid amount cap : Ptr) : Silent (Fund.deviation tmp mid amount cap) := by
  unfold Fund.deviation
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankWideTrace.absolute _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact require _ _

theorem premium (a f ix out : Ptr) : Silent (Fund.premium a f ix out) := by
  unfold Fund.premium
  iterate 7
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 6
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 9
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (deviation _ _ _ _)
  intro
  apply BankTrace.bind (deviation _ _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  split
  · apply BankTrace.bind (fun _ => rfl)
    intro
    apply BankTrace.bind (fun _ => rfl)
    intro
    exact BankWideTrace.divide _ _ _ _ _ _
  apply BankTrace.bind (fun _ => rfl)
  intro
  split <;> apply BankTrace.bind (fun _ => rfl) <;> intro <;>
    apply BankTrace.bind (fun _ => rfl) <;> intro <;> exact BankWideTrace.divide _ _ _ _ _ _

end Program.BankSampleTrace
