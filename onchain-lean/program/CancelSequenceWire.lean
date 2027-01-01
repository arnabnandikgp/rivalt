import CancelSequenceFrame
import CreateStore

namespace Program.CancelSequenceWire
open LeanSVM LeanSVM.Verify Venue Wire OwnerImage OwnerEvents
open CancelSequenceResult (first written fits allowed)
open CancelSequenceFrame (Effect)
variable {s t : SvmState} {m r : Ptr} {done : Bool} {ma rec : Bytes}

def accept (ma rec : Bytes) (done : Bool) :=
  done = true ∧ Wire.read rec 108 8+1 < 2^64 ∧ Wire.read ma 101 8+1 < 2^64

def raised (data : Bytes) (i : Nat) :=
  write64 data i (UInt64.ofNat (Wire.read data i 8)+1)

/-! The margin image can be its prefix through byte 108, or the
complete post-reservation image. Include the full execution record
to check that its final nonce is retained. -/
variable (margin : BytesAt s m ma) (record : BytesAt s r rec)
    (span : 109 ≤ ma.length) (width : rec.length = 124) (apart : m.toNat+ma.length ≤ r.toNat)
include margin record span width apart

theorem result :
    CancelSequence.advance m r done s = .ok () t ↔
      accept ma rec done ∧ t = written s m r := by
  have fit := record.fits
  have parent : (s.readU64 (m+101)).toNat = Wire.read ma 101 8 := read64 margin 101 span
  have exec : (s.readU64 (r+108)).toNat = Wire.read rec 108 8 := read64 record 108 (by omega)
  rw [CancelSequenceResult.result (by omega) (by omega),allowed,fits,fits,parent,exec,accept]

theorem admitted :
    (∃ t, CancelSequence.advance m r done s = .ok () t) ↔ accept ma rec done := by
  simp [result margin record span width apart]

theorem receipt (ok : CancelSequence.advance m r done s = .ok () t) :
    Effect s t m r ∧ BytesAt t m (raised ma 101) ∧ BytesAt t r (raised rec 108) := by
  have fit := record.fits
  have exec : s.readU64 (r+108) = UInt64.ofNat (Wire.read rec 108 8) := by
    rw [← read64 record 108 (by omega),UInt64.ofNat_toNat];rfl
  have parent : s.readU64 (m+101) = UInt64.ofNat (Wire.read ma 101 8) := by
    rw [← read64 margin 101 span,UInt64.ofNat_toNat];rfl
  have effect := CancelSequenceFrame.stored (by omega) (by omega) ok
  obtain ⟨_,rfl⟩ := (result margin record span width apart).mp ok
  have firstWrite : StoreImage.Updated s (first s r) r (raised rec 108) := by
    rw [first,exec]
    exact StoreImage.word record 108 _ (by omega)
  have unchanged := CreateStore.preserved firstWrite margin (.inr apart)
  have secondWrite : StoreImage.Updated (first s r) (written s m r) m (raised ma 101) := by
    rw [written,parent]
    exact StoreImage.word unchanged 101 _ span
  have size : (raised ma 101).length = ma.length := length64 ma 101 _ span
  exact ⟨effect,secondWrite.data,CreateStore.preserved secondWrite firstWrite.data
    (.inl (by rw [size];exact apart))⟩

end Program.CancelSequenceWire
