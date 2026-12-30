import BankTrace
import BankReceipt

namespace Program.BankChecks
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

open BankTrace OwnerEvents

theorem header (owner acc pid : Ptr) : Silent (OwnerEntry.marginHeader owner acc pid) := by
  unfold OwnerEntry.marginHeader
  apply BankTrace.bind (original _ _)
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  exact fun _ => BankTrace.key _ _ _

theorem address (owner acc pid : Ptr) : Silent (OwnerEntry.marginAddress owner acc pid) := by
  intro state
  have quiet : Silent (OwnerScratch.checkKey (state.stackSp-104) 4 pid 72 (AccountView.keyPtr acc)) := by
    unfold OwnerScratch.checkKey
    apply BankTrace.bind (response _ _ _ _)
    intro
    apply BankTrace.bind (require _ _)
    exact fun _ => BankTrace.key _ _ _
  exact quiet (OwnerScratch.marginArgs state owner acc)

theorem live (m code : Ptr) : Silent (OwnerEntry.marginLive m code) := by
  unfold OwnerEntry.marginLive
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => require _ _

theorem margin (owner acc pid code : Ptr) : Silent (Owner.requireMargin owner acc pid code) := by
  rw [OwnerEntry.marginParts]
  apply BankTrace.bind (header _ _ _)
  intro
  apply BankTrace.bind (address _ _ _)
  exact fun _ => live _ _

end Program.BankChecks
