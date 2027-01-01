import PlacementIndividualBookFrame
import PlacementIndividualBookRefusal

namespace Program.PlacementIndividualBookResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open PlacementIndividualBook (Input)
open PlacementIndividualBookDecision (Admitted admitted change)
open PlacementIndividualBookRefusal (reason rejection)
open PlacementIndividualBookFrame (Result counters changed)

variable {s t : SvmState} {m r prev held total code : Ptr} {opening done : Bool}
    {i : Nat} {ma rec : Raw} {raw : Bytes}

variable (h : Input s m r i ma rec raw)
include h

theorem commit (ok : Admitted ma rec raw prev held opening done) (total : Ptr) :
    ∃ t, PlacementPosting.book m r (slot m i) prev held total false opening done s = .ok () t ∧
      Result s t m r i ma rec raw prev held total opening done := by
  obtain ⟨u,step⟩ := change h ok.1 ok.2.1 total
  obtain ⟨v,op,writes,level⟩ := counters h step ok.2.2.2
  refine ⟨_,?_,changed h step writes level ok⟩
  rw [ok.2.2.1];exact op

theorem receipt (op : PlacementPosting.book m r (slot m i) prev held total false opening done s =
    .ok () t) : Result s t m r i ma rec raw prev held total opening done := by
  have ok := (admitted h).mp ⟨t,op⟩
  obtain ⟨u,run,out⟩ := commit h ok total
  rw [run] at op
  cases op
  exact out

/-- A late coverage or counter failure may return a state containing
slot stores. Projection to the committed state discards those stores.
No attempted event is emitted on either cross-booking branch. -/
theorem rollback (op : PlacementPosting.book m r (slot m i) prev held total false opening done s =
    .err code t) :
    ¬ Admitted ma rec raw prev held opening done ∧ code = reason raw prev held opening done ∧
    OwnerReceipt.visible s (PlacementPosting.book m r (slot m i) prev held total false opening done s)
      = s ∧ traceOf t = traceOf s := by
  have no : ¬ Admitted ma rec raw prev held opening done := by
    intro ok
    obtain ⟨v,run,_⟩ := commit h ok total
    rw [run] at op
    contradiction
  obtain ⟨v,run,undo,quiet⟩ := rejection h no total
  rw [run] at op
  cases op
  exact ⟨no,rfl,undo,quiet⟩

end Program.PlacementIndividualBookResult
