import CreateFresh

namespace Program.CreateStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage StoreImage Governance

/-! Check the common initialization stores and preserve all bytes after
the header, including any data already written by the external call. -/

def header (s : SvmState) (p tag : Ptr) (b : UInt8) :=
  ((s.writeU64 (p+0) tag).writeU8 (p+8) 7).writeU8 (p+9) b

theorem extend (pre xs ys : Bytes) (n : Nat) (w : pre.length = n) :
    Wire.put (pre ++ xs.drop n) n ys = (pre ++ ys) ++ xs.drop (n+ys.length) := by
  unfold Wire.put
  rw [← w,List.take_left,← List.drop_drop,List.drop_left,List.drop_drop]

theorem init {s : SvmState} {d : Ptr} {xs : Bytes} (im : BytesAt s (AccountView.dataPtr d) xs)
    (room : 10 ≤ xs.length) (tag : Ptr) (b : UInt8) :
    Create.init d tag b s = .ok () (header s (AccountView.dataPtr d) tag b) ∧
    Updated s (header s (AccountView.dataPtr d) tag b) (AccountView.dataPtr d)
      (encode 8 tag.toNat ++ [7,b] ++ xs.drop 10) := by
  refine ⟨rfl,?_⟩
  have a := StoreImage.word im 0 tag (by omega)
  have size := length64 xs 0 tag (by omega)
  have c := StoreImage.byte a.data 8 7 (by omega)
  have next := (overwrite (write64 xs 0 tag) [7] 8 (by simp;omega)).1
  have last := StoreImage.byte c.data 9 b (by omega)
  have len := (overwrite (Wire.put (write64 xs 0 tag) 8 [7]) [b] 9 (by simp;omega)).1
  have out := StoreImage.compose (StoreImage.compose a c next.symm) last len.symm
  have eq : write64 xs 0 tag = encode 8 tag.toNat ++ xs.drop 8 := by simp [write64,Wire.put,width]
  rw [eq,extend _ _ [7] 8 (width ..),show 8 + ([7] : Bytes).length = 9 by rfl,
    extend _ _ [b] 9 (by simp [width])] at out
  simp only [List.append_assoc,List.cons_append,List.nil_append] at out ⊢
  exact out

theorem copy {s : SvmState} {p src : Ptr} {xs ys : Bytes}
    (im : BytesAt s p xs) (input : BytesAt s src ys) (i : Nat) (n : Ptr)
    (len : ys.length = n.toNat) (pos : 0 < n.toNat) (room : i+n.toNat ≤ xs.length)
    (apart : p.toNat + xs.length ≤ src.toNat ∨ src.toNat + ys.length ≤ p.toNat) :
    memcpy (p+UInt64.ofNat i) src n s = .ok () (OwnerBytes.afterCopy s (p+UInt64.ofNat i) src n) ∧
    Updated s (OwnerBytes.afterCopy s (p+UInt64.ofNat i) src n) p (Wire.put xs i ys) := by
  have bound := im.fits
  have inputSize := input.fits
  have off : (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  have span : OwnerBytes.Span (p+UInt64.ofNat i) src n := ⟨by omega,by omega,by omega⟩
  refine ⟨OwnerBytes.copyStep _ _ _ _ span,?_⟩
  apply StoreImage.put im i ys (by omega) (by omega)
  · intro j hj
    rw [OwnerBytes.inside _ _ _ n j (by omega),input.data]
  · intro x no
    rw [len] at no
    exact OwnerBytes.outside _ _ _ _ span _ no
  · rfl

theorem preserved {s t : SvmState} {p src : Ptr} {xs ys : Bytes}
    (out : Updated s t p xs) (input : BytesAt s src ys)
    (apart : p.toNat + xs.length ≤ src.toNat ∨ src.toNat + ys.length ≤ p.toNat) :
    BytesAt t src ys := by
  refine ⟨input.fits,?_⟩
  intro i hi
  have len := input.fits
  have off : (src+UInt64.ofNat i).toNat = src.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  rw [out.frame _ (by unfold inSpanNat; omega),input.data]

abbrev protocolTag : Ptr := 0x288348732b65272d

def save (d k : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.init d protocolTag b
  memcpy (AccountView.dataPtr d+10) k 32

def protocolBytes (b : UInt8) (k : Key) : Bytes :=
  [45,39,101,43,115,72,131,40,7,b] ++ asBytes k

theorem saved {s : SvmState} {d src : Ptr} {xs : Bytes} {k : Key}
    (im : BytesAt s (AccountView.dataPtr d) xs) (size : xs.length = 42)
    (input : Address.Stored s src k)
    (apart : src.toNat + 32 ≤ (AccountView.dataPtr d).toNat) (b : UInt8) :
    ∃ t, save d src b s = .ok () t ∧
      Updated s t (AccountView.dataPtr d) (protocolBytes b k) := by
  obtain ⟨initStep,h⟩ := init im (by omega) protocolTag b
  have len : (encode 8 protocolTag.toNat ++ [7,b] ++ xs.drop 10).length = 42 := by
    simp [width,size]
  have sep : (AccountView.dataPtr d).toNat + (encode 8 protocolTag.toNat ++ [7,b] ++ xs.drop 10).length
      ≤ src.toNat ∨ src.toNat + (encode 32 k.toNat).length ≤ (AccountView.dataPtr d).toNat :=
    .inr (by rw [width];exact apart)
  obtain ⟨step,out⟩ := copy h.data (preserved h input.bytes sep) 10 32 (by rw [width];rfl)
    (by decide) (by rw [len];decide) sep
  refine ⟨OwnerBytes.afterCopy (header s (AccountView.dataPtr d) protocolTag b)
    (AccountView.dataPtr d+10) src 32,?_,?_⟩
  · simp only [save,Bind.bind,SolanaM.bind,initStep]
    exact step
  · have finish := StoreImage.compose h out (by simp [Wire.put,size,width])
    rw [extend _ _ _ 10 (by simp [width]),width,List.drop_eq_nil_of_le (by omega : xs.length ≤ 10+32),
      List.append_nil] at finish
    exact finish

end Program.CreateStore
