import OwnerRoutes

namespace Program.OwnerDual
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents StoreImage

/-! Two disjoint writable records. Every step carries both complete
byte images, including the inactive bytes, and its frame. -/

theorem half {s : SvmState} {p : Ptr} {xs : Bytes} (im : BytesAt s p xs)
    (i : Nat) (v : UInt16) (room : i+2 ≤ xs.length) :
    Updated s (s.writeU16 (p+UInt64.ofNat i) v) p (Wire.put xs i (encode 2 v.toNat)) := by
  have fits := im.fits
  have pos : (p+UInt64.ofNat i).toNat = p.toNat+i :=
    u64_add_ofNat_toNat_noWrap (by omega)
  apply StoreImage.put im i (encode 2 v.toNat) (by rw [width]; exact room) (by rw [width]; decide)
  · intro j hj
    have lt : j < 2 := by simpa only [width] using hj
    rw [OwnerImage.encodedByte,← MemBytes.readU16_mem_byte _ _ lt,readU16_writeU16_same,
      ← UInt8.toNat_inj,UInt16.toNat_toUInt8,UInt16.toNat_shiftRight,UInt16.toNat_ofNat',
      UInt8.toNat_ofNat',Nat.mod_eq_of_lt (by omega : 8*j < 2^16),
      Nat.mod_eq_of_lt (by omega : 8*j < 16)]
  · intro x no
    rw [width] at no
    unfold inSpanNat at no
    exact MemBytes.writeU16_mem_outside _ _ _ _ (by omega) (by omega)
  · rfl

def Apart (m p : Ptr) (a b : Nat) : Prop :=
  ∀ x, inSpanNat m a x → ¬ inSpanNat p b x

theorem carry {s t : SvmState} {m p : Ptr} {xs ys : Bytes} (im : BytesAt s m xs)
    (post : Updated s t p ys) (sep : Apart m p xs.length ys.length) :
    BytesAt t m xs := by
  refine ⟨im.fits,?_⟩
  intro i hi
  have := im.fits
  have pos : (m+UInt64.ofNat i).toNat = m.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  rw [post.frame _ (sep _ (by unfold inSpanNat; omega)),im.data]

structure Both (s t : SvmState) (m p : Ptr) (xs ys : Bytes) : Prop where
  left : BytesAt t m xs
  right : BytesAt t p ys
  sep : Apart m p xs.length ys.length
  frame : ∀ x, ¬inSpanNat m xs.length x → ¬inSpanNat p ys.length x → t.mem x = s.mem x
  quiet : traceOf t = traceOf s

theorem start {s : SvmState} {m p : Ptr} {xs ys : Bytes}
    (a : BytesAt s m xs) (b : BytesAt s p ys)
    (sep : m.toNat + xs.length ≤ p.toNat) : Both s s m p xs ys :=
  ⟨a,b,fun _ h k => by unfold inSpanNat at *; omega,fun _ _ _ => rfl,rfl⟩

theorem leftStep {s t u : SvmState} {m p : Ptr} {xs ys zs : Bytes}
    (a : Both s t m p xs ys) (b : Updated t u m zs) (len : zs.length = xs.length) :
    Both s u m p zs ys := by
  have sep : Apart m p zs.length ys.length := by rw [len]; exact a.sep
  exact ⟨b.data,carry a.right b (fun x h k => sep x k h),sep,
    fun x h k => (b.frame x h).trans (a.frame x (by rw [← len]; exact h) k),
    b.quiet.trans a.quiet⟩

theorem rightStep {s t u : SvmState} {m p : Ptr} {xs ys zs : Bytes}
    (a : Both s t m p xs ys) (b : Updated t u p zs) (len : zs.length = ys.length) :
    Both s u m p xs zs := by
  have sep : Apart m p xs.length zs.length := by rw [len]; exact a.sep
  exact ⟨carry a.left b sep,b.data,sep,
    fun x h k => (b.frame x k).trans (a.frame x h (by rw [← len]; exact k)),
    b.quiet.trans a.quiet⟩

theorem reversePut (xs a b : Bytes) (i j : Nat) (before : i+a.length ≤ j)
    (room : j+b.length ≤ xs.length) :
    Wire.put (Wire.put xs i a) j b = Wire.put (Wire.put xs j b) i a := by
  have hi : (xs.take i ++ a).length = i + a.length := by
    rw [List.length_append,List.length_take]; omega
  have hj : (xs.take j).length = j := by rw [List.length_take]; omega
  have take (u v : Bytes) (k : Nat) (le : u.length ≤ k) :
      (u ++ v).take k = u ++ v.take (k-u.length) := by
    conv => lhs; arg 1; rw [← Nat.add_sub_of_le le]
    rw [List.take_add,List.take_left,List.drop_left]
  have drop (u v : Bytes) (k : Nat) (le : u.length ≤ k) :
      (u ++ v).drop k = v.drop (k-u.length) := by
    conv => lhs; arg 1; rw [← Nat.add_sub_of_le le]
    rw [← List.drop_drop,List.drop_left]
  have hjb : (xs.take j ++ b).length = j+b.length := by rw [List.length_append,hj]
  unfold Wire.put
  rw [take _ _ j (by omega),drop _ _ (j+b.length) (by omega),hi,List.drop_drop,
    Nat.add_sub_of_le (by omega : i + a.length ≤ j + b.length),
    List.take_append_of_le_length (by omega : i ≤ (xs.take j ++ b).length),
    List.take_append_of_le_length (by omega : i ≤ (xs.take j).length),
    List.drop_append_of_le_length (by omega : i+a.length ≤ (xs.take j ++ b).length),
    List.drop_append_of_le_length (by omega : i+a.length ≤ (xs.take j).length)]
  simp only [List.take_take,List.drop_take,Nat.min_eq_left (by omega : i ≤ j),List.append_assoc]

end Program.OwnerDual
