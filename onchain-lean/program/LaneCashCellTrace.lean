import LaneCashIndex

namespace Program.LaneCashCellTrace
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankTrace (Silent require)
open BankWideTrace (absolute)
variable {p m : Ptr}

theorem consistent (p m : Ptr) : Silent (Tick.consistent p m) := by
  unfold Tick.consistent
  apply BankTrace.bind (fun _ => rfl)
  intro
  split
  · iterate 3
      apply BankTrace.bind (fun _ => rfl)
      intro
    exact require _ _
  · iterate 4
      apply BankTrace.bind (fun _ => rfl)
      intro
    exact require _ _

theorem backed (p w : Ptr) : Silent (Tick.backed p w) := by
  unfold Tick.backed
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 4
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact require _ _

theorem envelope (p : Ptr) : Silent (Tick.envelope p) := by
  unfold Tick.envelope
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (absolute _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 4
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (absolute _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  exact fun _ => rfl

theorem cell (p m : Ptr) : Silent (Tick.cellAt p m) := by
  unfold Tick.cellAt
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (consistent _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (backed _ _)
  intro
  apply BankTrace.bind (envelope _)
  intro
  exact fun _ => rfl

end Program.LaneCashCellTrace
