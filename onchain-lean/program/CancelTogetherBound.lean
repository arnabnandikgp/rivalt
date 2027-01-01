import CancelAliasSigned

namespace Program.CancelTogetherBound
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CancelGateInput (slots rows)
open CancelIsolatedIndex (count)
open CancelEntryReached (Reached)
open CancelClockService (slot)
open CollectSequence (bind)
variable {s t u post : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env}
variable {corrected : Bool}

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e false)
    (mode : byte (rows s p xs).ma 78 ≠ 0)
include h got mode

/-- Search validates the active length before returning any slot.
Oversized inputs need no assumption about the keeper walk. -/
theorem bounded (ok : CancelEntry.run corrected p height s = .ok () post) :
    PlaceIndex.count (rows s p xs).ma ≤ 16 := by
  rw [CancelEntryReached.split h got,CancelEntryRoute.direct] at ok
  dsimp only [CancelEntryRoute.finish,slots] at ok
  rw [bind got.fixed.bank.mode,beq_eq_false_iff_ne.mpr mode,ite_eq_right (by decide),
    CancelEntrySlot.expanded,CancelCrossPath.route,
    bind (CancelRightsTime.individual got.fixed.lookup.image got.fixed.lookup.length),
    bind_ok_iff] at ok
  obtain ⟨_,_,found,_⟩ := ok
  exact CancelClockCross.bounded got.fixed found

end Program.CancelTogetherBound
