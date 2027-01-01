import CancelCrossPost
import CancelCrossWire
import CancelPosted

namespace Program.CancelCrossPostInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open PackedBytes (atOffset)
open IndividualRead (terms Codec)
open CancelCrossResult (allowed written)
variable {s t u : SvmState} {m r p q held total revision code : Ptr}
    {ma rec old : Raw} {i : Nat} {expired done : Bool}

structure Input (s : SvmState) (m r : Ptr) (i : Nat) (ma rec : Raw) (p q : Ptr) (old : Raw) : Prop where
  cross : CancelCrossInput.Input s m r i ma rec
  row : BytesAt s p old.data
  length : old.data.length = 390
  codec : Codec old
  apart : r.toNat+124 ≤ p.toNat
  room : 232 ≤ s.stackSp.toNat
  above : s.stackSp.toNat ≤ m.toNat
  offset : q = atOffset p (terms old)

variable (h : Input s m r i ma rec p q old)
include h

theorem Input.high : s.stackSp.toNat ≤ p.toNat := by
  have := h.cross.apart
  have := h.apart
  have := h.above
  omega

theorem Input.preserved (out : CancelCrossFrame.Effect s u m r i ma rec held total) :
    BytesAt u p old.data := by
  have fit := h.row.fits
  have sep := h.apart
  have parent := h.cross.apart
  have endSlot := CancelCrossStage.room h.cross
  refine ⟨fit,?_⟩
  intro j hj
  have pos : (p+UInt64.ofNat j).toNat = p.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
  rw [out.keep _ (by unfold CancelCrossFrame.Outside CancelCrossStage.Unchanged;omega),
    h.row.data j hj]

theorem Input.ready (out : CancelCrossFrame.Effect s u m r i ma rec held total)
    (revision : Ptr) (expired : Bool) :
    ∃ t, CancelSave.signal p q revision total expired false u = .ok () t ∧
      CancelPosted.Posted u t p old revision total expired false := by
  rw [h.offset]
  exact CancelPosted.write (h.preserved out) h.length h.codec (by rw [out.level];exact h.high)
    (by rw [out.level];exact h.room) revision total expired false

end Program.CancelCrossPostInput
