import BankAdminCheck

namespace Program.BankAdminQuiet
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTrace OwnerEvents
open BankAdminCheck

theorem risk (d m a pid : Ptr) : Silent (Govern.risk d m a pid) := by
  rw [GovernRisk.parts]
  apply BankTrace.bind
  · unfold GovernRisk.inspect
    apply BankTrace.bind (header _ _ _ _ _)
    intro
    apply BankTrace.bind (BankTrace.writable _ _)
    intro
    iterate 2
      apply BankTrace.bind (BankTrace.key _ _ _)
      intro
    iterate 2
      apply BankTrace.bind (fun _ => rfl)
      intro
    apply BankTrace.bind (require _ _)
    intro
    apply BankTrace.bind (fun _ => rfl)
    exact fun _ => require _ _
  intro
  unfold GovernLookup.riskKey
  iterate 7
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact address _ _ _ _ _

theorem role (d a pid ix : Ptr) : Silent (Govern.role d a pid ix) := by
  rw [GovernRole.splitRole,GovernAccess.parts]
  apply BankTrace.bind
  · apply BankTrace.bind (owned _ _ _ _ _ _)
    intro
    unfold GovernLookup.roleKey
    iterate 8
      apply BankTrace.bind (fun _ => rfl)
      intro
    exact address _ _ _ _ _
  intro
  unfold GovernRole.change
  apply BankTrace.bind (fun _ => rfl)
  intro
  split
  · exact fun _ => rfl
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankQuiet.clock _)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  exact fun _ _ => rfl

theorem status (st ix : Ptr) : Silent (Govern.setStatus st ix) := by
  unfold Govern.setStatus
  iterate 4
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => BankQuiet.bump _ _

theorem configure (m st ix : Ptr) : Silent (Govern.configure m st ix) := by
  unfold Govern.configure
  iterate 9
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (BankQuiet.copy _ _ _)
  exact fun _ => BankQuiet.bump _ _

end Program.BankAdminQuiet
