import BankObservationApproval

namespace Program.BankObservationPublish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m st a code : Ptr} {profile : UInt8} {keys : Nat → Key}
open BankObservationInputs BankObservationFeed BankOriginal
open BankObservationRequired BankObservationDecision
open BankObservationBank BankObservationRoute
open BankObservationRuntime
open BankTrace BankAdminAttempt BankObservationComplete

theorem save (mp sp ap feed : Ptr) : Silent (ObserveProject.save mp sp ap feed) := by
  unfold ObserveProject.save
  apply BankTrace.bind (BankQuiet.copy _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  iterate 2
    apply BankTrace.bind (BankQuiet.copy _ _ _)
    intro
  iterate 3
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact fun _ => rfl

theorem emit (a clock : Ptr) : QuietError (Observe.emitRisk a clock) := by
  unfold Observe.emitRisk
  iterate 4
    apply before (fun _ => rfl)
    intro
  iterate 2
    apply before (BankQuiet.copy _ _ _)
    intro
  iterate 2
    apply before (fun _ => rfl)
    intro
  apply before (BankQuiet.copy _ _ _)
  intro
  iterate 6
    apply before (fun _ => rfl)
    intro
  intro u code v fail
  unfold sysLogData at fail
  contradiction

theorem quiet (x : Slots) (clock : Ptr) : QuietError (refresh x clock) := by
  unfold refresh
  rw [ObserveRefresh.parts]
  apply before (BankObservationQuiet.oracle _ _)
  intro
  apply before (BankQuiet.clock _)
  intro
  apply before (require _ _)
  intro
  apply before (BankObservationApproval.approve _ _ _ _ _)
  intro
  unfold ObservePublish.publish
  apply before (BankQuiet.bump _ _)
  intro
  apply before (save _ _ _ _)
  exact fun _ => emit _ _

theorem plain (x : Slots) (clock : Ptr) : QuietError (fiveSteps x clock) := by
  unfold fiveSteps
  exact before (BankObservationQuiet.inputs _ _) (fun _ => quiet _ _)

end Program.BankObservationPublish
