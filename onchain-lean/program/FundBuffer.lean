import FundReport

namespace Program.FundBuffer
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents EventBuffer

/-! Append fields of the funding event from the original input or a
completed account write. All offsets are measured from the event body. -/
structure Source (s : SvmState) (p : Ptr) (xs : Bytes) : Prop where
  image : BytesAt s p xs
  above : s.stackSp.toNat ≤ p.toNat

structure Prefix (cap : Nat) (s t : SvmState) (p : Ptr) (xs : Bytes) (n : Nat) : Prop where
  frame : Sized cap s t p xs
  length : xs.length = 16+n

variable {s t u : SvmState} {p q : Ptr} {xs ys : Bytes} {n cap : Nat}

theorem Source.part (h : Source s q ys) (i k : Nat) (fit : i+k ≤ ys.length)
    (pos : 0 < k := by decide) :
    Source s (q+UInt64.ofNat i) ((ys.drop i).take k) := by
  have len : ((ys.drop i).take k).length = k := by simp;omega
  have size := h.image.fits
  have off : (q+UInt64.ofNat i).toNat = q.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  have lower := h.above
  refine ⟨⟨by omega,?_⟩,by omega⟩
  apply Output.slice h.image
  intro j _
  rw [UInt64.add_assoc,← UInt64.ofNat_add]

theorem Prefix.atEnd (h : Prefix cap s t p xs n) :
    p+16+UInt64.ofNat n = p+UInt64.ofNat xs.length := by
  rw [h.length,UInt64.ofNat_add,UInt64.add_assoc];rfl

theorem Prefix.copy (h : Prefix cap s t p xs n) (src : Source s q ys) (k : Nat)
    (len : ys.length = k) (space : 16+n+k ≤ cap := by decide)
    (pos : 0 < k := by decide) :
    ∃ u, memcpy (p+16+UInt64.ofNat n) q (UInt64.ofNat k) t = .ok () u ∧
      Prefix cap s u p (xs++ys) (n+k) := by
  have bound := src.image.fits
  have small : (UInt64.ofNat k).toNat = k := by
    have room := h.frame.room
    have := s.stackSp.toNat_lt
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  obtain ⟨op,mem⟩ := copyAt h.frame src.image src.above _ (UInt64.ofNat k) h.atEnd
    (len.trans small.symm) (by omega) (by rw [h.length,small];exact space)
  exact ⟨_,op,mem,by rw [List.length_append,h.length,len,Nat.add_assoc]⟩

theorem Prefix.field (h : Prefix cap s t p xs n) (src : Source s q ys) (i k : Nat)
    (fit : i+k ≤ ys.length) (space : 16+n+k ≤ cap := by decide) (pos : 0 < k := by decide) :
    ∃ u, memcpy (p+16+UInt64.ofNat n) (q+UInt64.ofNat i) (UInt64.ofNat k) t = .ok () u ∧
      Prefix cap s u p (xs++(ys.drop i).take k) (n+k) :=
  h.copy (src.part i k fit pos) k (by simp;omega) space pos

theorem Prefix.word (h : Prefix cap s t p xs n) (src : Source s q ys) (i : Nat)
    (fit : i+8 ≤ ys.length) (space : 16+n+8 ≤ cap := by decide) :
    ∃ u, (do storeU64 (p+16) (UInt64.ofNat n) (← loadU64 q (UInt64.ofNat i))) t = .ok () u ∧
      Prefix cap s u p (xs++(ys.drop i).take 8) (n+8) := by
  have piece := src.part i 8 fit
  have len : ((ys.drop i).take 8).length = 8 := by simp;omega
  have size := piece.image.fits
  have eq := original h.frame _ piece.above (by omega)
  have w := wide h.frame _ (t.readU64 (q+UInt64.ofNat i)) h.atEnd (by rw [h.length];exact space)
  have field : encode 8 (t.readU64 (q+UInt64.ofNat i)).toNat = (ys.drop i).take 8 := by
    rw [eq,ObserveRiskWrite.load64 piece.image len]
  rw [field] at w
  exact ⟨_,rfl,w,by rw [List.length_append,h.length,len,Nat.add_assoc]⟩

theorem Prefix.small (h : Prefix cap s t p xs n) (src : Source s q ys) (i : Nat)
    (fit : i+4 ≤ ys.length) (space : 16+n+4 ≤ cap := by decide) :
    ∃ u, (do storeU32 (p+16) (UInt64.ofNat n) (← loadU32 q (UInt64.ofNat i))) t = .ok () u ∧
      Prefix cap s u p (xs++(ys.drop i).take 4) (n+4) := by
  have piece := src.part i 4 fit
  have len : ((ys.drop i).take 4).length = 4 := by simp;omega
  have size := piece.image.fits
  have eq : t.readU32 (q+UInt64.ofNat i) = s.readU32 (q+UInt64.ofNat i) := by
    apply MemBytes.readU32_of_mem_eq (by omega)
    intro y lo _
    exact h.frame.keeps y (Nat.le_trans piece.above lo)
  let dst := p+16+UInt64.ofNat n
  let v := t.readU32 (q+UInt64.ofNat i)
  have atEnd : dst = p+UInt64.ofNat xs.length := h.atEnd
  have room := h.frame.room
  have top := s.stackSp.toNat_lt
  have d : dst.toNat = p.toNat+xs.length := by
    rw [atEnd];exact u64_add_ofNat_toNat_noWrap (by have := h.length;omega)
  refine ⟨t.writeU32 dst v,rfl,?_,by rw [List.length_append,h.length,len,Nat.add_assoc]⟩
  have written : Output.Span (t.writeU32 dst v) dst (encode 4 v.toNat) :=
    Output.word32 (by rw [MemBytes.readU32_writeU32_self])
  have data : encode 4 v.toNat = (ys.drop i).take 4 := by
    unfold v
    rw [eq]
    apply List.ext_getElem (by rw [width,len])
    intro j hj hz
    exact (Output.word32 (s := s) (p := q+UInt64.ofNat i) rfl j hj).symm.trans (piece.image.data j hz)
  rw [data] at written
  apply extend h.frame atEnd (by rw [h.length,len];exact space) (by omega) written _ rfl
  intro y no
  unfold inSpanNat at no
  have := h.length
  exact MemBytes.writeU32_mem_outside _ _ _ _ (by omega) (by omega)

def header (capacity length tag : Ptr) : SolanaM Ptr := do
  let p ← stackAlloc capacity
  Owner.seed p 0 (p+16) length
  storeU64 (p+16) 0 tag
  storeU8 (p+16) 8 7
  return p

def headerBytes (p length tag : Ptr) := descriptor p length ++ encode 8 tag.toNat ++ [7]

theorem startHeader (s : SvmState) (capacity length tag : Ptr) (aligned : ((capacity+7) &&&
    0xfffffffffffffff8) = capacity) (min : 25 ≤ capacity.toNat) (space : capacity.toNat ≤ s.stackSp.toNat) :
    let p := s.stackSp-capacity
    ∃ t, header capacity length tag s = .ok p t ∧
      Prefix capacity.toNat s t p (headerBytes p length tag) 9 := by
  let p := s.stackSp-capacity
  have room : p.toNat+capacity.toNat = s.stackSp.toNat := by
    rw [show p = s.stackSp-capacity by rfl,u64_sub_toNat_noWrap space];omega
  have alloc : stackAlloc capacity s = .ok p {s with stackSp := p} :=
    (stackAlloc_ok_iff ..).mpr ⟨by rw [aligned],rfl⟩
  have b0 := startAt capacity.toNat s p (Nat.le_of_eq room)
  have b1 := wide b0 p (p+16) (by simp) (by simp;omega)
  have b2 := wide b1 (p+8) length (by simp [width]) (by simp [width];omega)
  have b3 := wide b2 (p+16) tag (by simp [width]) (by simp [width];omega)
  have b4 := single b3 (p+16+8) 7 (by simp [width,UInt64.add_assoc]) (by simp [width];omega)
  rw [List.nil_append] at b4
  refine ⟨_,?_,b4,by simp [headerBytes,descriptor,width]⟩
  simp only [header,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU64,rawStoreU64,
    storeU8,rawStoreU8,UInt64.add_zero,UInt64.zero_add]
  rfl

end Program.FundBuffer
