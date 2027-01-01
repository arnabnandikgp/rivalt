import LaneCashLanding
import ReleaseIndexed
import BankQuiet

namespace Program.LaneCashMigrationTrace
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open TickPath (Site)
open BankTrace (Silent require)
open LaneCashCellTrace (cell consistent backed envelope)
variable {s : SvmState} {ctx r layout p m : Ptr} {cap : Ptr} {siteA siteB : Site}

theorem depart (p m : Ptr) : Silent (Tick.depart p m) := by
  unfold Tick.depart
  apply BankTrace.bind (cell _ _)
  intro
  iterate 4
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  split
  case' isTrue =>
    iterate 2
      apply BankTrace.bind (fun _ => rfl)
      intro
  all_goals
    iterate 3
      apply BankTrace.bind (fun _ => rfl)
      intro
    apply BankTrace.bind (consistent _ _)
    intro
    apply BankTrace.bind (backed _ _)
    intro
    exact BankTrace.bind (envelope _) (fun _ _ => rfl)

theorem arrive (p m cap : Ptr) (same : Bool) : Silent (Tick.arrive p m cap same) := by
  unfold Tick.arrive
  apply BankTrace.bind (cell _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  split
  case' isTrue =>
    apply BankTrace.bind (BankQuiet.bump _ _)
    intro
  all_goals
    iterate 3
      apply BankTrace.bind (fun _ => rfl)
      intro
    apply BankTrace.bind (require _ _)
    intro
    iterate 9
      apply BankTrace.bind (fun _ => rfl)
      intro
    apply BankTrace.bind (consistent _ _)
    intro
    apply BankTrace.bind (backed _ _)
    intro
    exact BankTrace.bind (envelope _) (fun _ => require _ _)

theorem quiet (h : TickDispatch.Input s ctx layout cap siteA siteB) (r : Ptr) :
    observed (Tick.migrate ctx layout r s) = traceOf s := by
  rw [TickDispatch.route h r]
  exact BankTrace.bind (depart _ _) (fun _ =>
    BankTrace.bind (program:=loadU64 layout 56) (fun _ => rfl) (fun _ =>
    BankTrace.bind (arrive _ _ _ _) (fun _ => BankQuiet.copy _ _ _))) s

end Program.LaneCashMigrationTrace
