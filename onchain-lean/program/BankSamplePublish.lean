import BankSampleTrace

namespace Program.BankSamplePublish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundSampleAdmission FundSampleRoute
open GovernInput GovernLookup BankObserved BankOriginal OwnerScratch GovernCheck
variable {s t u v : SvmState} {p q len pid mp fp xp : Ptr} {xs ys : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {post : Raw} {log : Bytes}
open BankSampleForm
open BankSampleRuntime
open BankSampleLink
open BankSampleDecision BankTrace BankAdminAttempt

theorem emit (r m a f x i o : Ptr) : QuietError (Fund.emitSample r m a f x i o) := by
  unfold Fund.emitSample
  iterate 6
    apply before (fun _ => rfl)
    intro
  apply before (BankQuiet.copy _ _ _)
  intro
  apply before (BankQuiet.copy _ _ _)
  intro
  iterate 4
    apply before (fun _ => rfl)
    intro
  iterate 6
    apply before (BankQuiet.copy _ _ _)
    intro
  iterate 2
    apply before (fun _ => rfl)
    intro
  apply before (BankQuiet.copy _ _ _)
  intro
  apply before (BankQuiet.copy _ _ _)
  intro
  iterate 2
    apply before (fun _ => rfl)
    intro
  apply before (BankQuiet.copy _ _ _)
  intro
  intro s code t fail
  unfold sysLogData at fail
  contradiction

theorem sample (r m a f x i clk : Ptr) : QuietError (Fund.sample r m a f x i clk) := by
  unfold Fund.sample
  apply before (fun _ => rfl)
  intro
  apply before (BankSampleTrace.premium _ _ _ _)
  intro
  iterate 7
    apply before (fun _ => rfl)
    intro
  apply before (require _ _)
  intro
  apply before (BankFundIntegral.through _ _ _ _ _ _)
  intro
  iterate 6
    apply before (fun _ => rfl)
    intro
  apply before (BankQuiet.copy _ _ _)
  intro
  apply before (BankQuiet.copy _ _ _)
  intro
  exact emit _ _ _ _ _ _ _

theorem quiet (x : Slots) : QuietError (execute x) := by
  unfold execute
  apply before (BankSampleTrace.admission _)
  intro
  apply before (fun _ => rfl)
  intro
  apply before (BankQuiet.clock _)
  intro
  apply before (require _ _)
  intro
  apply before (BankSampleTrace.reporter _ _)
  intro
  unfold step FundSampleTransition.step
  apply before (BankSampleTrace.report _ _ _ _ _ _ _)
  intro
  exact sample _ _ _ _ _ _ _

end Program.BankSamplePublish
