import OwnerImage

/-! Relate a sequence of program stores to a serialized host image.
Addresses in Span use the machine's addition. BytesAt separately
requires that the entire image fits. -/
namespace Program.Output
open LeanSVM LeanSVM.Verify Venue Wire

def Span (s : SvmState) (p : Ptr) (xs : Bytes) : Prop :=
  ∀ i (hi : i < xs.length), s.mem (p + UInt64.ofNat i) = xs[i]

theorem join {s : SvmState} {p : Ptr} {xs ys : Bytes} {n : Nat}
    (len : xs.length = n) (a : Span s p xs) (b : Span s (p+UInt64.ofNat n) ys) :
    Span s p (xs ++ ys) := by
  intro i hi
  rw [List.length_append] at hi
  by_cases lt : i < xs.length
  · rw [List.getElem_append_left lt]; exact a _ lt
  rw [List.getElem_append_right (by omega),← b _ (by omega),UInt64.add_assoc,
    ← UInt64.ofNat_add,show n + (i - xs.length) = i by omega]

theorem word32 {s : SvmState} {p : Ptr} {x : Nat} (eq : (s.readU32 p).toNat = x) :
    Span s p (encode 4 x) := by
  subst x
  intro j hj
  have lt : j < 4 := by simpa only [width] using hj
  rw [OwnerImage.encodedByte,← MemBytes.readU32_mem_byte _ _ lt,← UInt8.toNat_inj,
    UInt32.toNat_toUInt8,UInt32.toNat_shiftRight,UInt32.toNat_ofNat',UInt8.toNat_ofNat',
    Nat.mod_eq_of_lt (by omega : 8*j < 2^32),Nat.mod_eq_of_lt (by omega : 8*j < 32)]

theorem word64 {s : SvmState} {p : Ptr} {x : Nat} (eq : (s.readU64 p).toNat = x) :
    Span s p (encode 8 x) := by
  subst x
  intro j hj
  have lt : j < 8 := by simpa only [width] using hj
  rw [OwnerImage.encodedByte,← MemBytes.readU64_mem_byte _ _ lt,← UInt8.toNat_inj,
    UInt64.toNat_toUInt8,UInt64.toNat_shiftRight,UInt64.toNat_ofNat',UInt8.toNat_ofNat',
    Nat.mod_eq_of_lt (by omega : 8*j < 2^64),Nat.mod_eq_of_lt (by omega : 8*j < 64)]

theorem blocks {s : SvmState} {p : Ptr} {n : Nat} {xs : List Bytes}
    (size : ∀ x ∈ xs, x.length = n)
    (each : ∀ i (h : i < xs.length), Span s (p + UInt64.ofNat (n*i)) xs[i]) :
    Span s p xs.flatten := by
  induction xs generalizing p with
  | nil => intro i hi; simp at hi
  | cons x xs ih =>
    rw [List.flatten_cons]
    apply join (size x (by simp))
    · have head := each 0 (by simp)
      rw [Nat.mul_zero,show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,List.getElem_cons_zero] at head
      exact head
    apply ih (fun y hy => size y (by simp [hy]))
    intro i hi
    have h := each (i+1) (by simpa)
    rw [List.getElem_cons_succ,Nat.mul_succ,Nat.add_comm,UInt64.ofNat_add,← UInt64.add_assoc] at h
    exact h

theorem slice {s t : SvmState} {p q : Ptr} {xs : Bytes} (im : OwnerImage.BytesAt s p xs)
    (off n : Nat) (keep : ∀ i, i < n → t.mem (q+UInt64.ofNat i) =
      s.mem (p+UInt64.ofNat (off+i))) :
    Span t q ((xs.drop off).take n) := by
  intro i hi
  simp only [List.length_take,List.length_drop] at hi
  rw [keep _ (by omega),im.data _ (by omega),List.getElem_take,List.getElem_drop]

theorem recover (xs : Bytes) :
    decode xs < 256^xs.length ∧ encode xs.length (decode xs) = xs := by
  induction xs with
  | nil => decide
  | cons x xs ih =>
    have small := x.toNat_lt
    rw [List.length_cons,Nat.pow_succ,decode,encode]
    refine ⟨by omega,?_⟩
    rw [show (x.toNat + 256*decode xs)/256 = decode xs by omega,ih.2,
      show UInt8.ofNat (x.toNat + 256*decode xs) = x by
        rw [← UInt8.toNat_inj,UInt8.toNat_ofNat']; omega]

theorem atWord {s : SvmState} {p : Ptr} {raw : CashWire.Raw} {i : Nat}
    (len : i + 8 ≤ raw.data.length) (eq : s.readU64 p = CashWire.word raw i) :
    Span s p ((raw.data.drop i).take 8) := by
  obtain ⟨bound,back⟩ := recover ((raw.data.drop i).take 8)
  have size : ((raw.data.drop i).take 8).length = 8 := by
    simp only [List.length_take,List.length_drop]; omega
  rw [size] at bound back
  have read : (s.readU64 p).toNat = decode ((raw.data.drop i).take 8) := by
    rw [eq,CashWire.word,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by exact bound)]
    rfl
  exact back ▸ word64 read

theorem cover {s : SvmState} {p : Ptr} {xs : Bytes} (i n : Nat) (len : i+n ≤ xs.length)
    (pre : Span s (p+UInt64.ofNat i) ((xs.drop i).take n))
    (rest : Span s (p+UInt64.ofNat (i+n)) (xs.drop (i+n))) :
    Span s (p+UInt64.ofNat i) (xs.drop i) := by
  have sized : ((xs.drop i).take n).length = n := by
    simp only [List.length_drop,List.length_take]; omega
  rw [UInt64.ofNat_add,← UInt64.add_assoc,← List.drop_drop] at rest
  have parts := join sized pre rest
  rw [List.take_append_drop] at parts
  exact parts

end Program.Output
