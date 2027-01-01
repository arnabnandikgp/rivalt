import CohortCloseFinishStage
import TickHeader

namespace Program.CohortCloseFinishDirection
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
variable {s : SvmState} {ip : Ptr}
open CohortCloseRule (Bundle)
open CohortClosePlan (portfolio receiverOK)
open CohortCloseLane (flip)
open CohortCloseSafety (Width)
open CohortCloseFinishStep (checked)
variable {q : CohortCloseWire.Slots} {b : CohortCloseRule.Bundle} {cell : Venue.Tick.Cell}

open CohortCloseFinishStage (position positionSize quantity)
open CohortCloseFinishPosition (turns direction)

theorem priorValue (b : Bundle) :
    (word b.ip.raw 57).toBitVec.toInt = (portfolio b).leg.q := by
  rw [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec,LaneEndSigns.wordNat]
  rfl

theorem newValue (w : Width b) (ok : receiverOK b cell.q)
    (im : BytesAt s ip (position b cell)) :
    (s.readU64 (ip+57)).toBitVec.toInt = (portfolio b).leg.q+cell.q := by
  have max := ok.2.2.2.1
  have lim := ok.2.2.2.2.1
  have size : (s.readU64 (ip+57)).toNat = Wire.read (position b cell) 57 8 :=
    read64 im 57 (by rw [positionSize w];have := w.ip;omega)
  apply (TickHeader.signed _ _ ⟨by omega,by omega⟩).mp
  rw [←UInt64.toNat_inj,size,quantity w,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  rfl

theorem checked (w : Width b) (ok : receiverOK b cell.q) (im : BytesAt s ip (position b cell)) :
    turns (word b.ip.raw 57) (s.readU64 (ip+57)) = flip b cell := by
  rw [direction,priorValue,newValue w ok im]
  rfl

end Program.CohortCloseFinishDirection
