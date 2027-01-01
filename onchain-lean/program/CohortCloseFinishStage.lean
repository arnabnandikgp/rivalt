import CohortCloseFinishStores
import CohortCloseSafety
import CohortCloseWire
import TickReadback

namespace Program.CohortCloseFinishStage
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CohortCloseRule (Bundle)
open CohortClosePlan (portfolio takeover)
open CohortCloseLane (location)
open CohortCloseSafety (Width)
open Venue.Tick (Cell)
open Cross (enc)
variable {b : Bundle} {cell : Cell} {gen : Nat}

def payload (b : Bundle) (cell : Cell) :=
  let leg := takeover (portfolio b) cell.q
  enc 8 leg.q ++ enc 16 leg.basis ++ enc 16 leg.checkpoint ++
    enc 16 leg.trading ++ enc 16 leg.funding

def position (b : Bundle) (cell : Cell) := put b.ip.raw.data 57 (payload b cell)
def execution (b : Bundle) (cell : Cell) (gen : Nat) :=
  put b.ex.raw.data 81 (location b cell gen)

theorem payloadSize (b : Bundle) (cell : Cell) : (payload b cell).length = 72 := by
  simp [payload,enc,width]

theorem locationSize (b : Bundle) (cell : Cell) (gen : Nat) :
    (location b cell gen).length = 27 := by
  unfold location
  split
  · rfl
  · simp [Venue.Tick.location,enc,width]

variable (w : Width b)
include w

theorem positionSize (cell : Cell) : (position b cell).length = b.ip.raw.data.length :=
  (overwrite _ _ _ (by rw [payloadSize];have := w.ip;omega)).1

theorem executionSize (cell : Cell) (gen : Nat) :
    (execution b cell gen).length = b.ex.raw.data.length :=
  (overwrite _ _ _ (by rw [locationSize];have := w.ex;omega)).1

theorem oldCount (cell : Cell) :
    Wire.read (position b cell) 129 8 = Wire.read b.ip.raw.data 129 8 := by
  exact disjointPut _ _ _ _ _ (by rw [payloadSize];have := w.ip;omega)
    (.inr (by rw [payloadSize];decide))

theorem priorCount (cell : Cell) (gen : Nat) (i : Nat) (later : 108 ≤ i) :
    Wire.read (execution b cell gen) i 8 = Wire.read b.ex.raw.data i 8 :=
  disjointPut _ _ _ _ _ (by rw [locationSize];have := w.ex;omega)
    (.inr (by rw [locationSize];exact later))

theorem quantity (cell : Cell) :
    Wire.read (position b cell) 57 8 = (((portfolio b).leg.q+cell.q) % (256^8)).toNat := by
  let leg := takeover (portfolio b) cell.q
  have h := TickReadback.field b.ip.raw.data []
    (enc 16 leg.basis ++ enc 16 leg.checkpoint ++ enc 16 leg.trading ++ enc 16 leg.funding)
    57 0 8 (leg.q % (256^8)).toNat rfl (by have := w.ip;omega) (by omega)
  simp only [List.nil_append,List.append_assoc,Nat.add_zero] at h
  unfold position payload
  simp only [List.append_assoc]
  exact h

end Program.CohortCloseFinishStage
