import BackstopReleaseSigned

namespace Program.BackstopRetirement
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopReleaseRule
variable {f : Fixed} {rt : Runtime} {rest out : List Row} {msg : Bytes}
    {slot : UInt64} {logs : List Bytes}

/-- The same membership invariant used by the isolated order loader.
It is a condition on the prior book, not an additional release check. -/
def Consistent (f : Fixed) :=
  byte f.membership.raw 81 = 2 ↔ 0 < read f.position.raw.data 145 4

/-- No accepted retirement can remove a live order from a consistent book.
A residual amount forces the empty-order check even without consistency. -/
theorem cleared (ok : approved rt msg f rest) :
    byte f.membership.raw 81 = 0 ∧
    (Consistent f ∨ read f.position.raw.data 149 8 ≠ 0 → read f.position.raw.data 145 4 = 0) := by
  obtain ⟨_,_,_,auth,_,terms⟩ := ok
  have absent : byte f.membership.raw 81 = 0 := auth.2.2.2.2.2.1.2.2.2.2.2
  refine ⟨absent,?_⟩
  rintro (initial|fraction)
  · have nonpositive : ¬ 0 < read f.position.raw.data 145 4 := by
      intro live
      have pending := initial.mpr live
      rw [absent] at pending
      contradiction
    omega
  · exact terms.2.2.2.2.2.2.2.2.2.resolve_left fraction

/-- Assignment after removing the released commitment is precisely the
sum for the surviving commitments if the budget was reconciled. -/
theorem reconciled (op : attempt rt slot msg (f.list rest) = (some out,logs))
    (initial : Consistent f) (other : List Nat)
    (budget : read f.budget.raw.data 60 8 = read f.capacity.raw.data 78 8 + other.sum) :
    read f.position.raw.data 145 4 = 0 ∧
    ∃ z y, out = outputs f rest z y ∧ y.assigned = other.sum ∧
      y.active = 0 ∧ y.closed = true ∧ LaneEndRule.settle y false = none := by
  obtain ⟨yes,z,y,_,settled,eq,_⟩ := BackstopReleaseReceipt.accepted.mp op
  have post := BackstopReleaseReceipt.effect settled
  have capacity := post.capacity
  exact ⟨(cleared yes).2 (.inl initial),z,y,eq,by omega,post.retired⟩

end Program.BackstopRetirement
