import FirmCounts

namespace Program.FirmLengths
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage FirmDecode MakerRegionInput
variable {s : SvmState} {p len b : Ptr} {x : Bytes}

open FirmCounts

def raw (s : SvmState) (p len : Ptr) : SvmStep Ptr :=
  if 83 ≤ len then
    if location s p + 4 ≤ len then
      if total s p ≤ len then
        if counts s p then .ok (total s p) s else .err 6014 s
      else .err Err.invalidInstructionData s
    else .err Err.invalidInstructionData s
  else .err Err.invalidInstructionData s

theorem testThen {α : Type} (cond : Bool) (c : Ptr) (v : Unit → SolanaM α) :
    (SolanaM.require cond c >>= v) s =
      if cond then v () s else .err c s := by
  cases cond <;> rfl

theorem wordThen {α : Type} (p off : Ptr) (rest : UInt32 → SolanaM α) :
    (loadU32 p off >>= rest) s = rest (s.readU32 (p+off)) s := rfl

theorem machine (s : SvmState) (p len : Ptr) :
    FirmInstall.lengths p len s = raw s p len := by
  simp only [FirmInstall.lengths,raw,first,second,location,total,counts,wordThen,testThen,
    UInt64.add_zero,decide_eq_true_eq,ge_iff_le]
  rfl

abbrev ready (x : Bytes) := size (x.drop 56) ≤ (x.drop 56).length

theorem decode (im : BytesAt s p x) (lenEq : len.toNat = x.length) :
    FirmInstall.lengths p len s =
      if ready x then
        if sizes (x.drop 56) then .ok (total s p) s else .err 6014 s
      else .err Err.invalidInstructionData s := by
  simp only [machine,raw,UInt64.le_iff_toNat_le,
    position,combined,lenEq,show (83 : Ptr).toNat = 83 by rfl]
  unfold ready size
  rw [List.length_drop]
  by_cases h : 83 ≤ x.length
  · rw [ite_eq_left h,left im h]
    by_cases room : 83+12*bids (x.drop 56) ≤ x.length
    · rw [ite_eq_left room,right im room]
      have test : counts s p = true ↔ sizes (x.drop 56) := by
        simp [counts,sizes,UInt64.le_iff_toNat_le,← UInt64.toNat_inj,left im h,right im room,and_assoc]
      simp only [test]
      have eq : 83+12*(bids (x.drop 56)+asks (x.drop 56)) ≤ x.length ↔
          27+12*(bids (x.drop 56)+asks (x.drop 56)) ≤ x.length-56 := by omega
      simp only [eq]
    · rw [ite_eq_right room,ite_eq_right (by omega)]
  · rw [ite_eq_right h,ite_eq_right (by omega)]

theorem values (im : BytesAt s p x) (ok : ready x) :
    (first s p).toNat = bids (x.drop 56) ∧ (second s p).toNat = asks (x.drop 56) ∧
    (total s p).toNat = 56+size (x.drop 56) ∧ 83 ≤ x.length := by
  unfold ready size at ok
  rw [List.length_drop] at ok
  rw [combined,left im (by omega),right im (by omega),size]
  omega

end Program.FirmLengths
