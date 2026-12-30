import RestingSplit

namespace Program.RestingFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RestingTerms (epochs ascending)
open PackedBytes (atOffset)
variable {s t : SvmState} {p a b c : Ptr} {exact : Bool} {msg : Bytes} {i j : Nat}

def Live (msg : Bytes) (i : Nat) :=
  0 < Wire.read msg (i+4) 8 ∧ 0 < Wire.read msg (i+12) 8 ∧
  0 < Wire.read msg (i+20) 8 ∧ 0 < Wire.read msg (i+28) 8

def Earlier (msg : Bytes) (i j : Nat) :=
  Wire.read msg i 4 < Wire.read msg j 4

variable (im : BytesAt s p msg)
include im

theorem word (j : Nat) (off : Ptr) (fit : j+off.toNat+8 ≤ msg.length) :
    (s.readU64 (atOffset p j+off)).toNat = Wire.read msg (j+off.toNat) 8 := by
  rw [PackedBytes.add]
  exact read64 im _ fit

theorem live (wide : i+44 ≤ msg.length) :
    epochs (atOffset p i) s = .ok () t ↔ Live msg i ∧ t = s := by
  have nz (x : Ptr) : x ≠ 0 ↔ 0 < x.toNat := by rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_zero];omega
  have field (off : Ptr) (fit : off.toNat ≤ 28) :
      s.readU64 (atOffset p i+off) ≠ 0 ↔ 0 < Wire.read msg (i+off.toNat) 8 := by
    rw [nz,word im _ _ (by omega)]
  simp only [epochs,bind_ok_iff,loadU64_ok_iff,require_ok_iff,Bool.and_eq_true,bne_iff_ne]
  constructor
  · rintro ⟨_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,⟨⟨⟨a,b⟩,c⟩,d⟩,rfl⟩
    exact ⟨⟨(field 4 (by decide)).mp a,(field 12 (by decide)).mp b,
      (field 20 (by decide)).mp c,(field 28 (by decide)).mp d⟩,rfl⟩
  · rintro ⟨⟨a,b,c,d⟩,rfl⟩
    exact ⟨_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      ⟨⟨⟨(field 4 (by decide)).mpr a,(field 12 (by decide)).mpr b⟩,
        (field 20 (by decide)).mpr c⟩,(field 28 (by decide)).mpr d⟩,rfl⟩

theorem earlier (one : i+4 ≤ msg.length) (two : j+4 ≤ msg.length) :
    ascending (atOffset p i) (atOffset p j) s = .ok () t ↔ Earlier msg i j ∧ t = s := by
  simp [ascending,bind_ok_iff,loadU32_ok_iff,require_ok_iff,UInt32.lt_iff_toNat_lt,
    atOffset,Earlier,← read32 im _ one,← read32 im _ two]
  constructor
  · rintro ⟨_,_,⟨rfl,rfl⟩,_,⟨rfl,rfl⟩,lt⟩;exact ⟨lt,rfl⟩
  · rintro ⟨lt,rfl⟩;exact ⟨_,_,⟨rfl,rfl⟩,_,⟨rfl,rfl⟩,lt⟩

end Program.RestingFields
