import FirmSegment
import MakerShapeRead

namespace Program.FirmRegion
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage MakerRegionInput FirmSurface
variable {x : Bytes} {k i count n : Nat} {s : SvmState}
    {p first stop offset slope previous index family : Ptr}

open FirmWalk FirmSegment

theorem atIndex : base (ptr p k) (UInt64.ofNat i) = ptr p (k+12*i) := by
  rw [base,ptr,ptr,UInt64.ofNat_add,UInt64.ofNat_mul,UInt64.add_assoc]
  rfl

theorem inputs (im : BytesAt s p x) (width : k+12*count ≤ x.length) (cap : count ≤ 64)
    (idx : i < count) :
    let r := FirmDecode.segment x (k+12*i)
    let q := base (ptr p k) (UInt64.ofNat i)
    (initial s (ptr p k) (UInt64.ofNat i)).toNat = firstLot x k i ∧
      (s.readU32 q).toNat = r.stop ∧ (s.readU32 (q+4)).toNat = r.offset ∧
      (s.readU32 (q+8)).toNat = r.slope := by
  have small : (UInt64.ofNat i).toNat = i := by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  simp only [initial,atIndex,FirmDecode.segment,firstLot,beq_iff_eq,← UInt64.toNat_inj,small,
    show (0:Ptr).toNat = 0 by rfl]
  refine ⟨?_,read32 im _ (by omega),?_,?_⟩
  · split
    · rfl
    · have eq : k+12*i = k+12*(i-1)+12 := by omega
      rw [eq,ptr,UInt64.ofNat_add,← UInt64.add_assoc,show UInt64.ofNat 12 = 12 by rfl,
        UInt64.add_sub_cancel]
      exact read32 im _ (by omega)
  · rw [show ptr p (k+12*i)+4 = ptr p (k+12*i+4) from MakerShapeRead.shift p _ 4]
    exact read32 im _ (by omega)
  · rw [show ptr p (k+12*i)+8 = ptr p (k+12*i+8) from MakerShapeRead.shift p _ 8]
    exact read32 im _ (by omega)

theorem rule (im : BytesAt s p x) (width : k+12*count ≤ x.length) (cap : count ≤ 64)
    (idx : i < count) (v family : Ptr) :
    let r := FirmDecode.segment x (k+12*i)
    let res := cell s (ptr p k) (UInt64.ofNat i) v family
    (res.1 = true ↔ accept (family == 1) (firstLot x k i) v.toNat r = true) ∧
    (res.1 = true → res.2.toNat = last r (firstLot x k i)) := by
  obtain ⟨a,b,c,d⟩ := inputs im width cap idx
  let q := base (ptr p k) (UInt64.ofNat i)
  have off : (s.readU32 (q+4)).toUInt64.toNat < 2^32 := by
    rw [UInt32.toNat_toUInt64]; exact UInt32.toNat_lt _
  have slope : (s.readU32 (q+8)).toUInt64.toNat < 2^32 := by
    rw [UInt32.toNat_toUInt64]; exact UInt32.toNat_lt _
  constructor
  · simp only [q,UInt32.toNat_toUInt64,c,d] at off slope
    simp only [cell,tests,accept,Bool.and_eq_true,Bool.or_eq_true,decide_eq_true_eq,beq_iff_eq,
      bne_iff_ne,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,UInt32.toNat_toUInt64,
      Bool.not_eq_true',beq_eq_false_iff_ne,off,slope,a,b,c,← UInt64.toNat_inj,d]
    simp
  · intro ok
    rw [show (cell s (ptr p k) (UInt64.ofNat i) v family).2.toNat = _ from price ok off slope]
    simp only [UInt32.toNat_toUInt64,a,b,c,d,last,spread]

end Program.FirmRegion
