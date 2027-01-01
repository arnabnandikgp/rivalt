import FirmLengths

namespace Program.FirmKind
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage FirmDecode MakerRegionInput
variable {s : SvmState} {p len b : Ptr} {x : Bytes}

open FirmCounts

open FirmLengths

def family (s : SvmState) (p : Ptr) := (s.readU8 (p+56)).toUInt64

def ok (s : SvmState) (p : Ptr) :=
  let ttl := s.readU16 (p+57)
  (family s p == 1 || family s p == 2) && ttl > 0 && ttl <= 800 &&
    s.readU64 (p+59) <= 100000000 && s.readU64 (p+67) <= 100000000

theorem machine (p : Ptr) (s : SvmState) :
    FirmInstall.kind p s =
      if ok s p then .ok (family s p) s else .err 6014 s := by
  have raw : FirmInstall.kind p s =
      (SolanaM.require (ok s p) 6014 >>= fun _ => pure (family s p)) s := rfl
  rw [raw,testThen]
  rfl

theorem familyEq (im : BytesAt s p x) (wide : 83 ≤ x.length) :
    (family s p).toNat = (unpack (x.drop 56)).family := by
  rw [family,UInt8.toNat_toUInt64]
  have entry := MakerShapeRead.byteAt (start im wide) 0 (by simp;omega)
  simp only [ptr,show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at entry
  exact entry

theorem header (im : BytesAt s p x) (wide : 83 ≤ x.length) :
    FirmInterval.header (unpack (x.drop 56)) = true ↔ sizes (x.drop 56) ∧ ok s p := by
  have part := start im wide
  have one : (s.readU16 (p+57)).toNat = Wire.read (x.drop 56) 1 2 := by
    have r := OwnerRead.read16 part 1 (by simp;omega)
    rw [UInt64.add_assoc] at r
    exact r
  have long : (s.readU64 (p+59)).toNat = Wire.read (x.drop 56) 3 8 := by
    have r := read64 part 3 (by simp;omega)
    rw [UInt64.add_assoc] at r
    exact r
  have short : (s.readU64 (p+67)).toNat = Wire.read (x.drop 56) 11 8 := by
    have r := read64 part 11 (by simp;omega)
    rw [UInt64.add_assoc] at r
    exact r
  have kind := familyEq im wide
  simp only [FirmInterval.header,ok,sizes,Bool.and_eq_true,Bool.or_eq_true,Bool.not_eq_true',
    List.isEmpty_eq_false_iff,ne_eq,← List.length_eq_zero_iff,(lengths (x.drop 56)).1,
    (lengths (x.drop 56)).2,beq_iff_eq,decide_eq_true_eq,gt_iff_lt,UInt16.lt_iff_toNat_lt,
    UInt16.le_iff_toNat_le,UInt64.le_iff_toNat_le,← UInt64.toNat_inj,kind,long,short,one]
  simp only [unpack]
  grind

end Program.FirmKind
