import OwnerProfile

/-! Recover the complete owner emptiness and delegation read relations
from a single byte image for each input buffer. -/
namespace Program.OwnerRead
open LeanSVM LeanSVM.Verify Venue CashWire Wire OwnerImage OwnerProof

theorem read16 {s : SvmState} {p : Ptr} {data : Bytes}
    (im : BytesAt s p data) (i : Nat) (fits : i + 2 ≤ data.length) :
    (s.readU16 (p+UInt64.ofNat i)).toNat = Wire.read data i 2 := by
  symm
  apply equalBytes im _ _ _ fits (UInt16.toNat_lt _)
  intro j hj
  rw [← MemBytes.readU16_mem_byte _ _ hj,← UInt8.toNat_inj,UInt16.toNat_toUInt8,
    UInt16.toNat_shiftRight,UInt16.toNat_ofNat',UInt8.toNat_ofNat',
    Nat.mod_eq_of_lt (by omega : 8*j < 2^16),Nat.mod_eq_of_lt (by omega : 8*j < 16)]

theorem wordAt {s : SvmState} {p : Ptr} {raw : Raw}
    (im : BytesAt s p raw.data) (i : Nat) (fits : i+8 ≤ raw.data.length) :
    s.readU64 (p+UInt64.ofNat i) = word raw i := by
  rw [word,← read64 im i fits,UInt64.ofNat_toNat]

theorem leg {s : SvmState} {p : Ptr} {data : Bytes}
    (im : BytesAt s p data) (base : Nat) (fits : base+96 ≤ data.length) :
    LegImage s (p+UInt64.ofNat base) data base := by
  refine ⟨fits,?_,?_⟩
  · intro i hi
    have r := read64 im (base+i.toNat) (by omega)
    rw [UInt64.ofNat_add,UInt64.ofNat_toNat,← UInt64.add_assoc] at r
    exact r
  · have r := read32 im (base+92) (by omega)
    rw [UInt64.ofNat_add,← UInt64.add_assoc] at r
    exact r

theorem margin {s : SvmState} {m : Ptr} {raw : Raw}
    (im : BytesAt s m raw.data) (size : raw.data.length = 1698)
    (cap : Wire.read raw.data 150 4 ≤ 16) :
    MarginImage s m raw := by
  have count : (s.readU32 (m+150)).toNat = Wire.read raw.data 150 4 := read32 im 150 (by omega)
  refine ⟨size,cap,count,wordAt im 91 (by omega),?_,?_⟩
  · have r := wordAt im (154+96*Wire.read raw.data 150 4) (by omega)
    rw [UInt64.ofNat_add,UInt64.ofNat_mul,← count,← UInt32.toNat_toUInt64,UInt64.ofNat_toNat] at r
    rw [← count]
    exact r
  · intro i hi
    exact leg im _ (by omega)

theorem delegate {s : SvmState} {ix : Ptr} {xs : Bytes}
    (im : BytesAt s ix xs) (size : xs.length = 49) :
    OwnerDelegate.Image s ix xs := by
  refine ⟨size,?_,?_⟩
  · have b := im.data 48 (by omega)
    have one : (xs.drop 48).take 1 = [xs[48]'(by omega)] := by
      apply List.ext_getElem (by simp [size])
      intro i hi hi'
      have zero : i = 0 := by simp at hi'; omega
      subst i
      rw [List.getElem_take,List.getElem_drop]
      rfl
    rw [Wire.read,one,SvmState.readU8]
    simpa [decode] using b
  · intro i hi
    have r := read64 im i.toNat (by omega)
    rw [UInt64.ofNat_toNat] at r
    exact r

end Program.OwnerRead
