import BankAttempt
import OwnerPosition

namespace Program.BankChildTrace
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

open BankTrace OwnerEvents

theorem header (ma acc pid : Ptr) : Silent (OwnerPosition.header ma acc pid) := by
  unfold OwnerPosition.header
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

theorem address (ma acc pid : Ptr) : Silent (OwnerPosition.address ma acc pid) := by
  intro state
  have quiet : Silent (OwnerScratch.checkKey (state.stackSp-120) 5 pid 88 (AccountView.keyPtr acc)) := by
    unfold OwnerScratch.checkKey
    apply BankTrace.bind (response _ _ _ _)
    intro
    apply BankTrace.bind (require _ _)
    exact fun _ => BankTrace.key _ _ _
  exact quiet (OwnerPosition.args state ma acc)

theorem position (ma acc pid : Ptr) : Silent (Owner.requirePosition ma acc pid) := by
  rw [OwnerPosition.parts]
  apply BankTrace.bind
  · unfold OwnerPosition.kind
    apply BankTrace.bind (fun _ => rfl)
    intro
    apply BankTrace.bind (fun _ => rfl)
    exact fun _ => require _ _
  intro
  apply BankTrace.bind (header _ _ _)
  intro
  apply BankTrace.bind (address _ _ _)
  intro
  unfold OwnerPosition.live
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => require _ _

theorem arguments (ix len tag : Ptr) : Silent (Owner.movementArgs ix len tag) := by
  unfold Owner.movementArgs
  split
  · apply BankTrace.bind (require _ _)
    intro
    apply BankTrace.bind (fun _ => rfl)
    exact fun _ => require _ _
  exact fun _ => rfl

theorem leg (p : Ptr) : Silent (Owner.clearLeg p) := by
  intro state
  rw [OwnerProof.checkLeg]
  split <;> rfl

end Program.BankChildTrace
