import CohortCloseFinishRule

namespace Program.CohortCloseFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CollectSequence (refused)
open FlatDefaultRule (advances)
variable {s t : SvmState} {ex : Ptr}
open CohortClosePlan (receiverOK)
open CohortCloseSettlement (counters)
open CohortCloseSafety (Width)
open CohortCloseFinishStep (checked denied)
variable {q : CohortCloseWire.Slots} {b : CohortCloseRule.Bundle} {cell : Venue.Tick.Cell} {gen : Nat}

open CohortCloseFinishRule (Data Written run input rule post)

variable (src : Data s q b cell gen) (w : Width b) (seq : advances b.ex 108)
  (ok : receiverOK b cell.q)
include src w seq ok

theorem possible (room : counters b cell) :
    ∃ t, run q b s = .ok () t ∧ Written s t q b cell gen := by
  have change := CohortCloseFinishDirection.checked w ok src.position
  obtain ⟨t,done,ef⟩ := CohortCloseFinishStores.written (input w src) change
    ((rule w seq).mpr room)
  exact ⟨t,done,post w ef⟩

/-- A late counter refusal keeps the attempted calls and both logs.
The transaction projection restores the supplied initial state. -/
theorem refused (bad : ¬counters b cell) (initial : SvmState) :
    ∃ t, run q b s = .err 6010 t ∧ traceOf t = traceOf s ∧ t.stackSp = s.stackSp ∧
      OwnerReceipt.visible initial (run q b s) = initial := by
  have change := CohortCloseFinishDirection.checked w ok src.position
  obtain ⟨t,done,quiet,level⟩ := CohortCloseFinishStores.denied (input w src) change
    (mt (rule w seq).mp bad)
  exact ⟨t,done,quiet,level,by rw [CohortCloseFinishRule.run,done];rfl⟩

theorem accepted (op : run q b s = .ok () t) :
    counters b cell ∧ Written s t q b cell gen := by
  by_cases h : counters b cell
  · obtain ⟨_,done,ef⟩ := possible src w seq ok h
    rw [op] at done
    cases done
    exact ⟨h,ef⟩
  · obtain ⟨_,bad,_⟩ := refused src w seq ok h s
    rw [op] at bad
    contradiction

theorem complete : (∃ t, run q b s = .ok () t) ↔ counters b cell := by
  constructor
  · rintro ⟨_,op⟩
    exact (accepted src w seq ok op).1
  · intro room
    obtain ⟨t,done,_⟩ := possible src w seq ok room
    exact ⟨t,done⟩

end Program.CohortCloseFinish
