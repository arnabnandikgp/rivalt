import LaneCashFixedGuard
import BankFundTrace
import BankActiveQuiet
import LaneEndQuiet

namespace Program.LaneCashQuiet
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashLocalChecks (margin)
open BankTrace (Silent)
open LaneCashFixedGuard (accounts)
variable {s : SvmState} {p pid l b d reg o rec layout ma pos lane : Ptr}
    {xs : List SerializedAccSpec} {i n : Nat}

theorem block (p n i : Ptr) : Silent (LaneCashGuard.block p n i) := by
  intro s
  rw [LaneCashClear.scan,LaneCashClear.test]
  split <;> rfl

theorem root (ma : Ptr) : Silent (margin ma) := by
  unfold margin LaneCashGuard.checkRoot
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (block _ _ _)
  intro
  apply BankTrace.bind (block _ _ _)
  intro
  apply BankTrace.bind (block _ _ _)
  intro
  exact block _ _ _

theorem budgetCheck (b l pid : Ptr) : Silent (LaneCashGuard.budget b l pid) := by
  rw [LaneCashBookGuard.parts]
  unfold LaneEndLinks.checkBudget
  apply BankTrace.bind (FirmPermitHeader.quiet _ _ _ _)
  intro
  apply BankTrace.bind (LaneEndAddresses.budgetSilent _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  exact BankTrace.require _ _

theorem maker (o d reg ma lane pos b pid : Ptr) :
    Silent (LaneCashMakerGuard.run o d reg ma lane pos b pid) := by
  unfold LaneCashMakerGuard.run LaneCashMakerGuard.live LaneCashBookGuard.tail
  apply BankTrace.bind (LaneEndQuiet.registration _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (MakerExitGuard.silentMargin _ _ _ _)
  intro
  apply BankTrace.bind (root _)
  intro
  apply BankTrace.bind (LaneEndQuiet.laneStep _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.bind (fun _ => rfl) (fun _ => BankTrace.require _ _))
  intro
  apply BankTrace.bind (LaneEndQuiet.position _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.bind (fun _ => rfl) (fun _ => BankTrace.require _ _))
  intro
  exact budgetCheck _ _ _

theorem lookup (pos rec pid : Ptr) : Silent (BankReleaseScratch.execKey pos rec pid) := by
  unfold BankReleaseScratch.execKey
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  exact BankAdminCheck.address _ _ _ _ _

theorem links (pos layout rec d : Ptr) : Silent (BankReleaseRecords.links pos layout rec d) := by
  unfold BankReleaseRecords.links
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  exact BankTrace.require _ _

theorem riskChecks (pos layout rec d pid : Ptr) :
    Silent (Release.records pos layout rec d pid) := by
  rw [BankReleaseRecords.splitRecords]
  apply BankTrace.bind (BankActiveQuiet.layout _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (BankAdminCheck.header _ _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  intro
  apply BankTrace.bind (lookup _ _ _)
  intro
  exact links _ _ _ _

theorem start (o d ma lane pos rec pid : Ptr) :
    Silent (LaneCashFixedGuard.start o d ma lane pos rec pid) := by
  unfold LaneCashFixedGuard.start LaneCashFixedGuard.first
  apply BankTrace.bind
  · apply BankTrace.bind (BankTrace.signature _ _)
    intro
    apply BankTrace.bind (BankTrace.original _ _)
    intro
    apply BankTrace.bind (BankTrace.original _ _)
    intro
    apply BankTrace.bind (BankTrace.original _ _)
    intro
    apply BankTrace.bind (BankTrace.original _ _)
    intro
    apply BankTrace.bind (BankTrace.original _ _)
    intro
    exact BankTrace.key _ _ _
  exact fun _ => BankFundTrace.domain _ _

theorem finish (pos layout rec d pid : Ptr) :
    Silent (LaneCashFixedGuard.finish pos layout rec d pid) := by
  unfold LaneCashFixedGuard.finish LaneCashFixedGuard.last
  apply BankTrace.bind
  · apply BankTrace.bind (BankTrace.original _ _)
    intro
    apply BankTrace.bind (BankTrace.key _ _ _)
    intro
    apply BankTrace.bind (BankTrace.writable _ _)
    intro
    exact BankTrace.key _ _ _
  exact fun _ => riskChecks _ _ _ _ _

theorem guards (p pid : Ptr) (xs : List SerializedAccSpec) : Silent (accounts p pid xs) := by
  rw [accounts,LaneCashFixedGuard.parts]
  apply BankTrace.bind (start _ _ _ _ _ _ _)
  intro
  apply BankTrace.bind (maker _ _ _ _ _ _ _ _)
  intro
  exact finish _ _ _ _ _

end Program.LaneCashQuiet
