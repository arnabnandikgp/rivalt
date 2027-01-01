import CohortCloseFinishPosition

namespace Program.CohortCloseFinishStores
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CollectSequence (bind refused)
variable {s t : SvmState} {ma ip ex prior : Ptr} {d a m pos rec : Bytes}
variable {j : Nat}
open CohortCloseFinishStep

open CohortCloseFinishPosition (touch result turns)
open CohortCloseFinishCounters (inc record ready)

structure Input (s : SvmState) (ma ip ex : Ptr) (m pos rec : Bytes) : Prop where
  margin : BytesAt s ma m
  position : BytesAt s ip pos
  execution : BytesAt s ex rec
  first : Apart ip pos.length ma m.length
  second : Apart ip pos.length ex rec.length
  third : Apart ma m.length ex rec.length
  ml : 109 ≤ m.length
  pl : 137 ≤ pos.length
  xl : 124 ≤ rec.length

structure Output (s t : SvmState) (ma ip ex : Ptr) (m pos rec : Bytes) (change : Bool) : Prop where
  margin : BytesAt t ma (inc m 101)
  position : BytesAt t ip (result pos change)
  execution : BytesAt t ex (record rec)
  frame : ∀ j, ¬inSpanNat ma m.length j → ¬inSpanNat ip pos.length j → ¬inSpanNat ex rec.length j →
    t.mem j = s.mem j
  trace : traceOf t = traceOf s
  stack : t.stackSp = s.stackSp

def Ready (m pos rec : Bytes) (change : Bool) :=
  ready m rec ∧ (change = false ∨ Room pos 129)

variable {change : Bool} (src : Input s ma ip ex m pos rec)
  (flag : turns prior (s.readU64 (ip+57)) = change)
include src flag

theorem written (ok : Ready m pos rec change) :
    ∃ t, CohortCloseReceiver.finish ma ip ex prior s = .ok () t ∧ Output s t ma ip ex m pos rec change := by
  obtain ⟨_,o1,c⟩ := CohortCloseFinishPosition.changed src.position src.pl ok.2
  obtain ⟨t,o2,d⟩ := CohortCloseFinishCounters.saved
    (retain c src.margin src.first) (retain c src.execution src.second) src.third src.ml src.xl ok.1
  refine ⟨t,?_,d.margin,?_,d.execution,?_,d.trace.trans c.out.quiet,d.stack.trans c.level⟩
  · rw [CohortCloseFinishPosition.split,flag,bind o1,o2]
  · apply FundEvent.move c.out.data
    intro j lo hi
    rw [c.len] at hi
    have a := src.first
    have b := src.second
    unfold Apart at a b
    exact d.frame j (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · intro j left center right
    exact (d.frame j left right).trans (c.out.frame _ (by rw [c.len];exact center))

theorem denied (bad : ¬Ready m pos rec change) :
    ∃ t, CohortCloseReceiver.finish ma ip ex prior s = .err 6010 t ∧
      traceOf t = traceOf s ∧ t.stackSp = s.stackSp := by
  by_cases ok : change = false ∨ Room pos 129
  · obtain ⟨_,o1,c⟩ := CohortCloseFinishPosition.changed src.position src.pl ok
    obtain ⟨t,o2,quiet,stack⟩ := CohortCloseFinishCounters.failed
      (retain c src.margin src.first) (retain c src.execution src.second) src.third src.ml src.xl
      (fun yes => bad ⟨yes,ok⟩)
    refine ⟨t,?_,quiet.trans c.out.quiet,stack.trans c.level⟩
    rw [CohortCloseFinishPosition.split,flag,bind o1,o2]
  · have o1 := CohortCloseFinishPosition.failed src.position src.pl ok
    refine ⟨s,?_,rfl,rfl⟩
    rw [CohortCloseFinishPosition.split,flag,refused o1]

end Program.CohortCloseFinishStores
