import MakerLadder

namespace Program.MakerShapeRead
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape
variable {x : Bytes} {k i base count : Nat} {s t : SvmState}
    {p first stop amount slope previous index size lastPrice : Ptr}

open MakerRegionInput

theorem byteAt (im : BytesAt s p x) (i : Nat) (fit : i < x.length) :
    (s.readU8 (ptr p i)).toNat = Wire.read x i 1 := by
  symm
  refine equalBytes im i 1 _ fit (UInt8.toNat_lt _) ?_
  intro j hj
  have : j = 0 := by omega
  subst j
  simp [SvmState.readU8,ptr]

theorem shift (p : Ptr) (k i : Nat) : ptr p k + UInt64.ofNat i = ptr p (k+i) := by
  rw [ptr,ptr,UInt64.ofNat_add,UInt64.add_assoc]

theorem target (n : Nat) (bound : n < 2^64) :
    ((if 2*n < 256^8 then (n:Int) else (n:Int) - 256^8).natAbs ≤ 100000000) ↔
      n ≤ 100000000 ∨ 18446744073609551616 ≤ n := by
  split <;> omega

def Basic (x : Bytes) (k : Nat) :=
  (Wire.read x k 1 = 0 ∨ Wire.read x k 1 = 1 ∨ Wire.read x k 1 = 3) ∧
  (1 ≤ Wire.read x (k+1) 2 ∧ Wire.read x (k+1) 2 ≤ 800) ∧
  (RiskWire.signed x (k+3) 8).natAbs ≤ 100000000 ∧
  (1 ≤ Wire.read x (k+11) 8 ∧ Wire.read x (k+11) 8 ≤ 100000000) ∧
  Wire.read x (k+19) 8 ≤ 1000 ∧ Wire.read x (k+27) 8 ≤ 100000000 ∧
  Wire.read x (k+35) 8 ≤ 100000000 ∧
  (0 < Wire.read x (k+43) 1 ∨ 0 < Wire.read x (k+44) 1)

def test (s : SvmState) (p : Ptr) :=
  let mode := s.readU8 p
  let ttl := s.readU16 (p+1)
  let target := s.readU64 (p+3)
  let step := s.readU64 (p+11)
  let tick := s.readU64 (p+19)
  let long := s.readU64 (p+27)
  let short := s.readU64 (p+35)
  let bids := s.readU8 (p+43)
  let asks := s.readU8 (p+44)
  (mode == 0 || mode == 1 || mode == 3) && 0 < ttl && ttl <= 800 &&
    (target <= 100000000 || target >= 18446744073609551616) && 0 < step && step <= 100000000 &&
    tick <= 1000 && long <= 100000000 && short <= 100000000 && (bids != 0 || asks != 0)

theorem guard (im : BytesAt s p x) (width : k+429 ≤ x.length) :
    test s (ptr p k) = true ↔ Basic x k := by
  have one : (s.readU16 (ptr p k+1)).toNat = Wire.read x (k+1) 2 := by
    rw [show ptr p k+1 = ptr p (k+1) from shift p k 1];exact OwnerRead.read16 im _ (by omega)
  have word (i : Nat) (hi : i ≤ 35) :
      (s.readU64 (ptr p k + UInt64.ofNat i)).toNat = Wire.read x (k+i) 8 := by
    rw [shift]; exact read64 im _ (by omega)
  have count (i : Nat) (hi : i ≤ 44) :
      (s.readU8 (ptr p k + UInt64.ofNat i)).toNat = Wire.read x (k+i) 1 := by
    rw [shift]; exact byteAt im _ (by omega)
  have h3 : (s.readU64 (ptr p k+3)).toNat = Wire.read x (k+3) 8 := word 3 (by decide)
  have h11 : (s.readU64 (ptr p k+11)).toNat = Wire.read x (k+11) 8 := word 11 (by decide)
  have h19 : (s.readU64 (ptr p k+19)).toNat = Wire.read x (k+19) 8 := word 19 (by decide)
  have h27 : (s.readU64 (ptr p k+27)).toNat = Wire.read x (k+27) 8 := word 27 (by decide)
  have h35 : (s.readU64 (ptr p k+35)).toNat = Wire.read x (k+35) 8 := word 35 (by decide)
  have h43 : (s.readU8 (ptr p k+43)).toNat = Wire.read x (k+43) 1 := count 43 (by decide)
  have h44 : (s.readU8 (ptr p k+44)).toNat = Wire.read x (k+44) 1 := count 44 (by decide)
  simp only [test,Basic,ge_iff_le,ne_eq,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,bne_iff_ne,decide_eq_true_eq,
    UInt16.le_iff_toNat_le,UInt16.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,UInt64.lt_iff_toNat_lt,
    ← UInt8.toNat_inj,byteAt im k (by omega),one,h3,h11,h19,h27,h35,h43,h44,
    RiskWire.signed,target _ (OwnerDelegate.readBound _ _ 8)]
  simp
  omega

end Program.MakerShapeRead
