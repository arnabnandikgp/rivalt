import CancelSlotResult

namespace Program.CancelSlotWire
open LeanSVM LeanSVM.Verify Venue Wire OwnerImage OwnerEvents
open CancelSlotResult (allowed written Effect)
variable {s t : SvmState} {p held code : Ptr} {raw : Bytes}

/-- The generation is the last word of the preserved 84-byte prefix. -/
def suffix (raw : Bytes) (held : Ptr) :=
  encode 8 (Wire.read raw 84 8-held.toNat) ++ encode 4 (Wire.read raw 92 4-1)

def image (raw : Bytes) (held : Ptr) := Wire.put raw 84 (suffix raw held)

theorem widthOf (raw : Bytes) (held : Ptr) : (suffix raw held).length = 12 := by
  rw [suffix,List.length_append,width,width]

theorem unchanged (len : raw.length = 96) (held : Ptr) :
    (image raw held).length = 96 ∧ (image raw held).take 84 = raw.take 84 := by
  obtain ⟨len',keep,_⟩ := overwrite raw (suffix raw held) 84 (by rw [widthOf,len];decide)
  exact ⟨len'.trans len,keep⟩

variable (im : BytesAt s p raw) (len : raw.length = 96)
include im len

theorem guards :
    allowed s p held ↔ held.toNat ≤ Wire.read raw 84 8 ∧ 0 < Wire.read raw 92 4 := by
  have a : (s.readU64 (p+84)).toNat = Wire.read raw 84 8 := read64 im 84 (by omega)
  have b : (s.readU32 (p+92)).toNat = Wire.read raw 92 4 := read32 im 92 (by omega)
  rw [allowed,a,b]

theorem result :
    CancelSlot.change p held s = .ok () t ↔
      (held.toNat ≤ Wire.read raw 84 8 ∧ 0 < Wire.read raw 92 4) ∧ t = written s p held := by
  rw [CancelSlotResult.result,guards im len]

theorem refusal :
    CancelSlot.change p held s = .err code t ↔
      ((held.toNat > Wire.read raw 84 8 ∧ code = 6013) ∨
       (held.toNat ≤ Wire.read raw 84 8 ∧ Wire.read raw 92 4 = 0 ∧ code = 6010)) ∧ t = s := by
  have a : (s.readU64 (p+84)).toNat = Wire.read raw 84 8 := read64 im 84 (by omega)
  have b : (s.readU32 (p+92)).toNat = Wire.read raw 92 4 := read32 im 92 (by omega)
  rw [CancelSlotResult.refusal,a,b]

theorem receipt (ok : CancelSlot.change p held s = .ok () t) :
    Effect s t p held ∧ StoreImage.Updated s t p (image raw held) := by
  have fit := im.fits
  rw [len] at fit
  have out := CancelSlotResult.stored fit ok
  have a : (s.readU64 (p+84)).toNat = Wire.read raw 84 8 := read64 im 84 (by omega)
  have b : (s.readU32 (p+92)).toNat = Wire.read raw 92 4 := read32 im 92 (by omega)
  have amount := out.released
  have count := out.count
  have off : (p+UInt64.ofNat 84).toNat = p.toNat+84 := u64_add_ofNat_toNat_noWrap (by omega)
  refine ⟨out,StoreImage.put im 84 (suffix raw held) (by rw [widthOf,len];decide)
    (by rw [widthOf];decide) ?_ ?_ out.trace⟩
  · refine Output.join (width ..) (Output.word64 ?_) ?_
    · change (t.readU64 (p+84)).toNat = _
      omega
    · rw [UInt64.add_assoc]
      exact Output.word32 (show (t.readU32 (p+92)).toNat = Wire.read raw 92 4-1 by omega)
  · intro z no
    rw [widthOf] at no
    exact out.keep z (by unfold inSpanNat at no;omega)

end Program.CancelSlotWire
