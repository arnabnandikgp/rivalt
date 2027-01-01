import CancelEntry
import CancelCrossPathTotals

namespace Program.CancelEntrySlot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open PackedBytes (atOffset)
open IndividualRead (terms Codec)
open CancelCrossPath (route run)
open CancelSearchResult (Linked)
open CancelSearchRule (lookup)
open RestingBalance (opened)
open CancelRightsTime (due)
open CancelRightsBranch (needs)
open CollectSequence (bind refused)
variable {s t u : SvmState} {x m k r p q height now revision n code : Ptr}
    {ma rec old : Raw} {i : Nat} {corrected : Bool} {actor : Key}

open CancelCrossPathInput (Input selected)
variable {next : Ptr → Ptr → Bool → Bool → SolanaM Unit} {check : Ptr → SolanaM Bool}
theorem expanded :
    CancelEntry.cross corrected x m k r p q height now revision n check =
      (CancelCrossPath.route corrected x m k r p q height now fun found total expired needed => do
        let pos ← inputAddr found 96
        let done ← if needed then check total else pure (n == 0)
        CancelCrossRelease.commit m r pos p q revision total expired done) := rfl

variable (h : Input s x m k r p q actor ma rec old)
include h

theorem bounded (low : 0x400000000 ≤ m.toNat) (hit : selected ma rec old i) :
    inputAddr (slot m i) 96 s = .ok (slot m i) s := by
  have input := (h.post hit.2.1).cross
  have pos := input.pos
  have apart := input.apart
  have fit := input.fit
  have bound := input.active
  have cap := input.cap
  exact inputAddr_ok (by omega) (by change (slot m i).toNat + 96 < 2^64;omega) s

/-- The extra destination check discharges a compiler requirement.
The same slot was selected and no valid serialized branch is lost. -/
theorem equivalent (low : 0x400000000 ≤ m.toNat) :
    CancelEntry.cross corrected x m k r p q height now revision n check s =
      CancelCrossPath.run corrected x m k r p q height now revision n check s := by
  by_cases found : ∃ i, selected ma rec old i
  · obtain ⟨i,hit⟩ := found
    rw [expanded,CancelCrossPath.run,CancelCrossPathStep.enter h hit,
      CancelCrossPathStep.enter h hit,bind (bounded h low hit)]
  · rw [expanded,CancelCrossPath.run,CancelCrossPathStep.missing h found,
      CancelCrossPathStep.missing h found]

end Program.CancelEntrySlot
