import CohortCloseEventTakeover
import CohortCloseEventLayout

namespace Program.CohortCloseEventMovement
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CollectSequence (bind)
variable {s t : SvmState} {ctx ex : Ptr} {e : OrderRule.Row} {old dest : Bytes}
open CohortCloseEventInput

open CohortCloseEventMovementStart (total stable start records)
open CohortCloseEventLayout (prior current parts)
open CohortCloseEventDetail (lengths)

theorem sizeEq (old dest : Bytes) : (total old dest).toNat = 87+size old+size dest := by
  have one := lengths old
  have two := lengths dest
  rw [total,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]

theorem logged (src : Movement s ctx ex e old dest) (depth : 256 ≤ s.stackSp.toNat) :
    ∃ t, CohortCloseEmit.movement ctx ex s = .ok () t ∧
      GovernEmit.Emits s t (CohortCloseEventInput.movement e old dest) ∧
      t.stackSp = s.stackSp-256 := by
  obtain ⟨_,alloc,h⟩ := FundBuffer.startHeader s 256 (total old dest) 0x69ba7d4503072022
    (by decide) (by decide) depth
  obtain ⟨_,o1,c⟩ := start src h
  obtain ⟨_,_,o2,o3,z⟩ := records src c
  have sz : (CohortCloseEventInput.movement e old dest).length = (total old dest).toNat :=
    (CohortCloseEventTakeover.width z).trans (sizeEq old dest).symm
  have done := EventBuffer.finishAt (total old dest) (by decide) z.frame sz
  have h1 := stable ex (s.stackSp-256) _ _ _ o1
  have h2 := prior _ _ _ _ _ o2
  have h3 := current _ _ _ _ _ _ o3
  refine ⟨_,?_,⟨OwnerEmit.loggedTrace _ z.frame.trace,z.frame.keeps⟩,?_⟩
  · rw [parts src,bind alloc,bind o1,bind o2,bind o3]
    exact done
  · exact h3.trans (h2.trans (h1.trans (SweepFeesBuffer.headerDepth alloc)))

theorem lengthsChecked (old dest : Bytes) :
    (total old dest).toNat = 89 ∨ (total old dest).toNat = 163 ∨
    (total old dest).toNat = 237 := by
  rw [sizeEq,size,size]
  split <;> split <;> decide

end Program.CohortCloseEventMovement
