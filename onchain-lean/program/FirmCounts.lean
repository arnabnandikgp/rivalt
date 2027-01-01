import FirmScan

namespace Program.FirmCounts
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage FirmDecode MakerRegionInput
variable {s : SvmState} {p len b : Ptr} {x : Bytes}

def first (s : SvmState) (p : Ptr) := (s.readU32 (p+75)).toUInt64
def location (s : SvmState) (p : Ptr) := 79+12*first s p
def second (s : SvmState) (p : Ptr) := (s.readU32 (p+location s p)).toUInt64
def total (s : SvmState) (p : Ptr) := 83+12*(first s p+second s p)

abbrev sizes (t : Bytes) := (bids t ≠ 0 ∨ asks t ≠ 0) ∧ bids t ≤ 64 ∧ asks t ≤ 64

def counts (s : SvmState) (p : Ptr) :=
  (first s p != 0 || second s p != 0) && first s p <= 64 && second s p <= 64

theorem start (im : BytesAt s p x) (h : 83 ≤ x.length) :
    BytesAt s (p+56) (x.drop 56) := by
  have part := FundChunk.part im 56 (x.length-56) (by omega) (by omega)
  rw [List.take_of_length_le (by simp)] at part
  exact part

theorem left (im : BytesAt s p x) (h : 83 ≤ x.length) :
    (first s p).toNat = bids (x.drop 56) := by
  rw [first,UInt32.toNat_toUInt64]
  have r := read32 (start im h) 19 (by simp;omega)
  rw [UInt64.add_assoc] at r
  exact r

theorem position (s : SvmState) (p : Ptr) :
    (location s p+4).toNat = 83+12*(first s p).toNat := by
  have cap : (first s p).toNat < 2^32 := by
    rw [first,UInt32.toNat_toUInt64];exact UInt32.toNat_lt _
  rw [location,UInt64.toNat_add,UInt64.toNat_add,UInt64.toNat_mul]
  simp only [show (79:Ptr).toNat = 79 by rfl,show (12:Ptr).toNat = 12 by rfl,
    show (4:Ptr).toNat = 4 by rfl]
  have bound : 12*(first s p).toNat < 2^64 := by omega
  rw [Nat.mod_eq_of_lt bound]
  have fit : 79+12*(first s p).toNat < 2^64 := by omega
  rw [Nat.mod_eq_of_lt fit,Nat.mod_eq_of_lt (by omega)]
  omega

theorem ptrAsk (im : BytesAt s p x) (h : 83 ≤ x.length) :
    p+location s p = ptr (p+56) (23+12*bids (x.drop 56)) := by
  rw [← left im h,ptr,UInt64.ofNat_add,UInt64.ofNat_mul,UInt64.ofNat_toNat,
    ← UInt64.add_assoc,UInt64.add_assoc p,UInt64.add_assoc p]
  rfl

theorem right (im : BytesAt s p x) (h : 83+12*bids (x.drop 56) ≤ x.length) :
    (second s p).toNat = asks (x.drop 56) := by
  have ok : 83 ≤ x.length := by omega
  rw [second,UInt32.toNat_toUInt64,ptrAsk im ok]
  exact read32 (start im ok) _ (by rw [List.length_drop];omega)

theorem combined (s : SvmState) (p : Ptr) :
    (total s p).toNat = 83+12*((first s p).toNat+(second s p).toNat) := by
  have l : (first s p).toNat < 2^32 := by
    rw [first,UInt32.toNat_toUInt64];exact UInt32.toNat_lt _
  have r : (second s p).toNat < 2^32 := by
    rw [second,UInt32.toNat_toUInt64];exact UInt32.toNat_lt _
  rw [total,UInt64.toNat_add,UInt64.toNat_mul,UInt64.toNat_add]
  simp only [show (83:Ptr).toNat = 83 by rfl,show (12:Ptr).toNat = 12 by rfl]
  have add : (first s p).toNat+(second s p).toNat < 2^64 := by omega
  have mul : 12*((first s p).toNat+(second s p).toNat) < 2^64 := by omega
  rw [Nat.mod_eq_of_lt add,Nat.mod_eq_of_lt mul,Nat.mod_eq_of_lt (by omega)]

end Program.FirmCounts
