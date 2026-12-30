import OwnerRead

/-! Compose byte-accurate writebacks to one account, preserving every
other byte. A store also preserves the program's observable records. -/
namespace Program.StoreImage
open LeanSVM LeanSVM.Verify Venue Wire OwnerImage OwnerEvents

structure Updated (s t : SvmState) (p : Ptr) (xs : Bytes) : Prop where
  data : BytesAt t p xs
  frame : ∀ x, ¬ inSpanNat p xs.length x → t.mem x = s.mem x
  quiet : traceOf t = traceOf s

theorem compose {s t u : SvmState} {p : Ptr} {xs ys : Bytes}
    (a : Updated s t p xs) (b : Updated t u p ys) (len : xs.length = ys.length) :
    Updated s u p ys :=
  ⟨b.data,fun x no => (b.frame x no).trans (a.frame x (by rw [len]; exact no)),
    b.quiet.trans a.quiet⟩

theorem put {s t : SvmState} {p : Ptr} {xs : Bytes} (im : BytesAt s p xs)
    (atByte : Nat) (ys : Bytes) (room : atByte + ys.length ≤ xs.length)
    (nonempty : 0 < ys.length)
    (span : Output.Span t (p+UInt64.ofNat atByte) ys)
    (keep : ∀ x, ¬ inSpanNat (p+UInt64.ofNat atByte) ys.length x → t.mem x = s.mem x)
    (quiet : traceOf t = traceOf s) :
    Updated s t p (Wire.put xs atByte ys) := by
  have fits := im.fits
  have pos : (p+UInt64.ofNat atByte).toNat = p.toNat+atByte :=
    u64_add_ofNat_toNat_noWrap (by omega)
  have size := (overwrite xs ys atByte room).1
  refine ⟨⟨by rw [size]; exact fits,?_⟩,?_,quiet⟩
  · have head : Output.Span t p (xs.take atByte) := by
      intro i hi
      rw [List.length_take] at hi
      have off : (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
      rw [keep _ (by unfold inSpanNat; omega),List.getElem_take,im.data _ (by omega)]
    have right : Output.Span t (p+UInt64.ofNat (atByte+ys.length)) (xs.drop (atByte+ys.length)) := by
      intro i hi
      rw [List.length_drop] at hi
      have off : (p+UInt64.ofNat (atByte+ys.length+i)).toNat =
        p.toNat+(atByte+ys.length+i) := u64_add_ofNat_toNat_noWrap (by omega)
      rw [UInt64.add_assoc,← UInt64.ofNat_add,keep _ (by unfold inSpanNat; omega),
        im.data _ (by omega),List.getElem_drop]
    have width : (xs.take atByte).length = atByte := by rw [List.length_take]; omega
    exact Output.join (by rw [List.length_append,width]) (Output.join width head span) right
  · intro x no
    rw [size] at no
    apply keep
    unfold inSpanNat at *
    omega

theorem word {s : SvmState} {p : Ptr} {xs : Bytes} (im : BytesAt s p xs)
    (i : Nat) (v : UInt64) (room : i+8 ≤ xs.length) :
    Updated s (s.writeU64 (p+UInt64.ofNat i) v) p (write64 xs i v) := by
  have fits := im.fits
  have pos : (p+UInt64.ofNat i).toNat = p.toNat+i :=
    u64_add_ofNat_toNat_noWrap (by omega)
  apply put im i (encode 8 v.toNat) (by rw [width]; exact room) (by rw [width]; decide)
  · exact Output.word64 (by rw [SvmState.readU64_writeU64_same])
  · intro x no
    rw [width] at no
    unfold inSpanNat at no
    exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  · rfl

theorem byte {s : SvmState} {p : Ptr} {xs : Bytes} (im : BytesAt s p xs)
    (i : Nat) (v : UInt8) (room : i+1 ≤ xs.length) :
    Updated s (s.writeU8 (p+UInt64.ofNat i) v) p (Wire.put xs i [v]) := by
  apply put im i [v] room (by simp)
  · intro j hj
    have zero : j = 0 := by simp at hj; omega
    subst j
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero]
    exact MemBytes.readU8_writeU8_self _ _ _
  · intro x no
    apply MemBytes.writeU8_mem_outside
    rintro rfl
    simp [inSpanNat] at no
  · rfl

end Program.StoreImage
