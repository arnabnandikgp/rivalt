import FundFinalHost

namespace Program.FundChunk
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire

/-! Contiguous writes can form a record inside an already allocated
event or a subrange of an account. Their frame includes both sides. -/
structure Chunk (s t : SvmState) (p : Ptr) (n : Nat) (xs : Bytes) : Prop where
  len : xs.length = n
  write : StoreImage.Updated s t p xs
  level : t.stackSp = s.stackSp

variable {s t u : SvmState} {p q : Ptr} {n m : Nat} {xs ys : Bytes}

theorem Chunk.frame (c : Chunk s t p n xs) (j : Ptr) (no : ¬inSpanNat p n j) :
    t.mem j = s.mem j := c.write.frame j (by rw [c.len];exact no)

theorem Chunk.join (a : Chunk s t p n xs) (b : Chunk t u q m ys)
    (addr : q = p+UInt64.ofNat n) (room : p.toNat+n < 2^64) :
    Chunk s u p (n+m) (xs++ys) := by
  have eq : q.toNat = p.toNat+n := by rw [addr,u64_add_ofNat_toNat_noWrap room]
  have len := b.write.data.fits
  rw [b.len] at len
  have width : (xs++ys).length = n+m := by rw [List.length_append,a.len,b.len]
  refine ⟨width,⟨⟨by rw [width];omega,?_⟩,?_,b.write.quiet.trans a.write.quiet⟩,b.level.trans a.level⟩
  · refine Output.join a.len ?_ (by rw [← addr];exact b.write.data.data)
    intro i hi
    rw [a.len] at hi
    have atByte : (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    rw [b.frame _ (by unfold inSpanNat;omega),a.write.data.data]
  · intro j no
    rw [width] at no
    unfold inSpanNat at no
    exact (b.frame _ (by unfold inSpanNat;omega)).trans (a.frame _ (by unfold inSpanNat;omega))

theorem Chunk.keep (a : Chunk s t p n xs) (im : BytesAt s q ys)
    (sep : p.toNat+n ≤ q.toNat ∨ q.toNat+ys.length ≤ p.toNat) : BytesAt t q ys :=
  CreateStore.preserved a.write im (by rw [a.len];exact sep)

theorem word (s : SvmState) (p v : Ptr) (room : p.toNat+8 ≤ 2^64) :
    Chunk s (s.writeU64 p v) p 8 (encode 8 v.toNat) := by
  refine ⟨width ..,⟨⟨by rw [width];exact room,Output.word64 (by rw [SvmState.readU64_writeU64_same])⟩,?_,rfl⟩,rfl⟩
  intro j no
  rw [width] at no
  unfold inSpanNat at no
  exact MemBytes.writeU64_mem_outside _ _ _ _ room (by omega)

theorem small (s : SvmState) (p : Ptr) (v : UInt32) (room : p.toNat+4 ≤ 2^64) :
    Chunk s (s.writeU32 p v) p 4 (encode 4 v.toNat) := by
  refine ⟨width ..,⟨⟨by rw [width];exact room,Output.word32 (by rw [MemBytes.readU32_writeU32_self])⟩,?_,rfl⟩,rfl⟩
  intro j no
  rw [width] at no
  unfold inSpanNat at no
  exact MemBytes.writeU32_mem_outside _ _ _ _ room (by omega)

theorem half (s : SvmState) (p : Ptr) (v : UInt16) (room : p.toNat+2 ≤ 2^64) :
    Chunk s (s.writeU16 p v) p 2 (encode 2 v.toNat) := by
  refine ⟨width ..,⟨⟨by rw [width];exact room,?_⟩,?_,rfl⟩,rfl⟩
  · intro j hj
    have lt : j < 2 := by simpa only [width] using hj
    rw [OwnerImage.encodedByte,← MemBytes.readU16_mem_byte _ _ lt,readU16_writeU16_same,
      ← UInt8.toNat_inj,UInt16.toNat_toUInt8,UInt16.toNat_shiftRight,UInt16.toNat_ofNat',
      UInt8.toNat_ofNat',Nat.mod_eq_of_lt (by omega : 8*j < 2^16),
      Nat.mod_eq_of_lt (by omega : 8*j < 16)]
  · intro j no
    rw [width] at no
    unfold inSpanNat at no
    exact MemBytes.writeU16_mem_outside _ _ _ _ room (by omega)

theorem byte (s : SvmState) (p : Ptr) (v : UInt8) :
    Chunk s (s.writeU8 p v) p 1 [v] := by
  refine ⟨rfl,⟨⟨by have := p.toNat_lt;simp;omega,?_⟩,?_,rfl⟩,rfl⟩
  · intro i hi
    have z : i = 0 := by simpa using hi
    subst i
    simp [SvmState.writeU8]
  · intro j no
    have ne : j ≠ p := by intro eq;subst j;simp [inSpanNat] at no
    simp [SvmState.writeU8,ne]

theorem wide {v : Nat} (h : Stored s t p v) (fit : Fits p) :
    Chunk s t p 16 (encode 16 v) := by
  have data := WideMemory.bytes t p fit
  rw [h.eq] at data
  exact ⟨width ..,⟨data,fun _ k => h.keep _ (by rw [width] at k;exact k),h.quiet⟩,h.level⟩

theorem encodeAt (im : BytesAt s p xs) (len : xs.length = 16) :
    encode 16 (value s p) = xs := by
  have eq := WideMemory.read im 0 (by omega)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,Wire.read,List.drop_zero,
    List.take_of_length_le (by omega)] at eq
  rw [eq,← len]
  exact (Output.recover xs).2

theorem copy (im : BytesAt s q xs) (len : xs.length = 16) (fit : Fits p) :
    ∃ u, Wide.copy p q s = .ok () u ∧ Chunk s u p 16 xs := by
  obtain ⟨u,op,h⟩ := WideOperation.copy s fit q
  have out := wide h fit
  rw [encodeAt im len] at out
  exact ⟨u,op,out⟩

theorem part (im : BytesAt s p xs) (i n : Nat) (fit : i+n ≤ xs.length) (pos : 0 < n := by decide) :
    BytesAt s (p+UInt64.ofNat i) ((xs.drop i).take n) := by
  have size := im.fits
  refine ⟨?_,?_⟩
  · rw [u64_add_ofNat_toNat_noWrap (by omega),List.length_take,List.length_drop];omega
  · apply Output.slice im
    intro j _
    rw [UInt64.add_assoc,← UInt64.ofNat_add]

end Program.FundChunk
