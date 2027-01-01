import CohortCloseFinishDirection

namespace Program.CohortCloseFinishRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open FlatDefaultRule (advances)
variable {s t : SvmState} {ma ip ex : Ptr}
variable {j : Nat}
open CohortCloseRule (Bundle)
open CohortCloseWire (Slots)
open CohortCloseLane (flip receiverRows)
open CohortCloseSettlement (counters)
open CohortCloseSafety (Width)
open CohortCloseFinishStep (Room update Apart)
open AccountView (dataPtr)
open Venue.Tick (Cell)
variable {q : CohortCloseWire.Slots} {b : CohortCloseRule.Bundle} {cell : Venue.Tick.Cell} {gen : Nat}

open CohortCloseFinishStage (position execution positionSize executionSize oldCount priorCount)
open CohortCloseFinishCounters (record inc ready)
open CohortCloseFinishPosition (result)
open CohortCloseFinishStores (Ready)

structure Data (s : SvmState) (q : Slots) (b : Bundle) (cell : Cell) (gen : Nat) : Prop where
  margin : BytesAt s (dataPtr q.ma) b.ma.raw.data
  position : BytesAt s (dataPtr q.ip) (CohortCloseFinishStage.position b cell)
  execution : BytesAt s (dataPtr q.ex) (CohortCloseFinishStage.execution b cell gen)
  first : Apart (dataPtr q.ip) b.ip.raw.data.length (dataPtr q.ma) b.ma.raw.data.length
  second : Apart (dataPtr q.ip) b.ip.raw.data.length (dataPtr q.ex) b.ex.raw.data.length
  third : Apart (dataPtr q.ma) b.ma.raw.data.length (dataPtr q.ex) b.ex.raw.data.length

structure Written (s t : SvmState) (q : Slots) (b : Bundle) (cell : Cell) (gen : Nat) : Prop where
  margin : BytesAt t (dataPtr q.ma) (receiverRows b cell gen).ma.raw.data
  position : BytesAt t (dataPtr q.ip) (receiverRows b cell gen).ip.raw.data
  execution : BytesAt t (dataPtr q.ex) (receiverRows b cell gen).ex.raw.data
  frame : ∀ j, ¬inSpanNat (dataPtr q.ma) b.ma.raw.data.length j →
    ¬inSpanNat (dataPtr q.ip) b.ip.raw.data.length j →
    ¬inSpanNat (dataPtr q.ex) b.ex.raw.data.length j → t.mem j = s.mem j
  trace : traceOf t = traceOf s
  stack : t.stackSp = s.stackSp

abbrev run (q : Slots) (b : Bundle) :=
  CohortCloseReceiver.finish (dataPtr q.ma) (dataPtr q.ip) (dataPtr q.ex) (word b.ip.raw 57)

variable (w : Width b)
include w

theorem input (src : Data s q b cell gen) :
    CohortCloseFinishStores.Input s (dataPtr q.ma) (dataPtr q.ip) (dataPtr q.ex) b.ma.raw.data
      (position b cell) (execution b cell gen) := by
  have ma := w.ma
  have ip := w.ip
  refine ⟨src.margin,src.position,src.execution,?_,?_,by rw [executionSize w];exact src.third,by omega,?_,?_⟩
  · rw [positionSize w];exact src.first
  · rw [positionSize w,executionSize w];exact src.second
  · rw [positionSize w];omega
  · rw [executionSize w];exact w.ex

theorem rule (seq : advances b.ex 108) :
    Ready b.ma.raw.data (position b cell) (execution b cell gen) (flip b cell) ↔ counters b cell := by
  unfold Ready ready Room
  rw [priorCount w _ _ _ (by decide),priorCount w _ _ _ (by decide),oldCount w]
  exact ⟨fun h => ⟨h.1.1,h.1.2.2,h.2⟩,fun h => ⟨⟨h.1,seq,h.2.1⟩,h.2.2⟩⟩

theorem post (ef : CohortCloseFinishStores.Output s t (dataPtr q.ma) (dataPtr q.ip) (dataPtr q.ex)
    b.ma.raw.data (position b cell) (execution b cell gen) (flip b cell)) : Written s t q b cell gen := by
  refine ⟨ef.margin,?_,?_,?_,ef.trace,ef.stack⟩
  · have h := ef.position
    unfold result inc update at h
    rw [oldCount w] at h
    exact h
  · have h := ef.execution
    unfold record inc update at h
    rw [priorCount w _ _ 108 (by decide),priorCount w _ _ 116 (by decide)] at h
    exact h
  · have h := ef.frame
    rw [positionSize w,executionSize w] at h
    exact h

end Program.CohortCloseFinishRule
