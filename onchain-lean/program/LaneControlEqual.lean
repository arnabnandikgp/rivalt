import LaneControlPacket

namespace Program.LaneControlEqual
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput GovernCheck
variable {s t : SvmState} {a b n : Ptr} {x y : Bytes}

theorem same (left : BytesAt s a x) (right : BytesAt s b y)
    (lx : x.length = n.toNat) (ly : y.length = n.toNat) :
    s.memcmpLoop a b n.toNat 0 = 0 ↔ x = y := by
  rw [SvmState.memcmpLoop_eq_zero_iff]
  simp only [UInt64.zero_add,SvmState.readU8]
  constructor
  · intro h
    apply List.ext_getElem (lx.trans ly.symm)
    intro i hi hj
    rw [←left.data i hi,←right.data i hj]
    exact h i (by omega)
  · rintro rfl i hi
    rw [left.data _ (by omega),right.data _ (by omega)]

theorem moved (p : Ptr) (i : Nat) (k : Ptr) :
    ({s with stackSp := p} : SvmState).memcmpLoop a b i k = s.memcmpLoop a b i k := by
  induction i generalizing k with
  | zero => rfl
  | succ i ih => simp only [SvmState.memcmpLoop,SvmState.readU8,ih];rfl

def out (s : SvmState) (a b n : Ptr) :=
  let p := s.stackSp-8
  ({s with stackSp := p} : SvmState).writeU32 p (s.memcmpLoop a b n.toNat 0)

theorem read (left : BytesAt s a x) (right : BytesAt s b y)
    (lx : x.length = n.toNat) (ly : y.length = n.toNat)
    (room : 8 ≤ s.stackSp.toNat) (align : s.stackSp.toNat % 4 = 0) :
    LaneControl.equal a b n s = if x = y then .ok () (out s a b n) else .err 6014 (out s a b n) := by
  let p := s.stackSp-8
  have pos : p.toNat+8 = s.stackSp.toNat := by
    unfold p
    rw [u64_sub_toNat_noWrap (by exact room),show (8:Ptr).toNat = 8 by rfl];omega
  have first : stackAlloc 8 s = .ok p {s with stackSp := p} := rfl
  have cmp : sysMemcmp a b n p {s with stackSp := p} = .ok () (out s a b n) := by
    rw [sysMemcmp,ite_eq_right (by simp;omega),moved]
    rfl
  have get : loadU32 p 0 (out s a b n) = .ok (s.memcmpLoop a b n.toNat 0) (out s a b n) := by
    simp only [loadU32,rawLoadU32,UInt64.add_zero,out,p,MemBytes.readU32_writeU32_self]
  rw [LaneControl.equal,MakerClock.bind first,MakerClock.bind cmp,MakerClock.bind get]
  simp only [SolanaM.require,beq_iff_eq,same left right lx ly]
  split <;> rfl

theorem spec (left : BytesAt s a x) (right : BytesAt s b y)
    (lx : x.length = n.toNat) (ly : y.length = n.toNat)
    (room : 8 ≤ s.stackSp.toNat) (align : s.stackSp.toNat % 4 = 0) :
    Spec s (LaneControl.equal a b n s) 8 (x = y) := by
  have pos : (s.stackSp-8).toNat+8 = s.stackSp.toNat := by
    rw [u64_sub_toNat_noWrap (by exact room),show (8:Ptr).toNat = 8 by rfl];omega
  rw [read left right lx ly room align]
  split
  · next eq =>
    refine ⟨iff_of_true ⟨_,rfl⟩ eq,?_⟩
    intro t ok
    cases ok
    refine ⟨pos,?_,rfl⟩
    intro j hj
    exact MemBytes.writeU32_mem_outside _ _ _ _ (by have := j.toNat_lt;omega) (by omega)
  · next ne => exact ⟨iff_of_false (by rintro ⟨_,h⟩;contradiction) ne,by intros;contradiction⟩

end Program.LaneControlEqual
