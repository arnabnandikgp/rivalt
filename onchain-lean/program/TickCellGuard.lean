import TickCell

namespace Program.TickCellGuard
open LeanSVM LeanSVM.Verify Venue OwnerImage WideMemory FundSigned TickCell

/-! Occupancy is the equivalence of one bit and a nonzero count. A
nonempty aggregate also has to agree with the member's direction. -/
def direction (c : Venue.Tick.Cell) (q : Int) := c.count ≠ 0 → (c.q < 0 ↔ q < 0)

theorem masked (bits off : Ptr) (h : off.toNat < 64) :
    bits &&& (1 <<< off) = 0 ↔ bits.toNat.testBit off.toNat = false := by
  have fit : 2^off.toNat < 2^64 := Nat.pow_lt_pow_right (by decide) h
  rw [← UInt64.toNat_inj,UInt64.toNat_and,UInt64.toNat_shiftLeft,Nat.mod_eq_of_lt h,
    Nat.shiftLeft_eq,UInt64.toNat_one,Nat.one_mul,Nat.mod_eq_of_lt fit,UInt64.toNat_zero]
  constructor
  · intro eq
    have test := congrArg (fun n : Nat => n.testBit off.toNat) eq
    simpa [Nat.testBit_and,Nat.testBit_two_pow] using test
  · intro clear
    apply Nat.eq_of_testBit_eq
    intro j
    by_cases same : off.toNat = j
    · subst j
      simp [Nat.testBit_and,clear]
    · simp [Nat.testBit_and,same]

theorem bitmap (bits off : Ptr) (count : UInt32) (h : off.toNat < 64) :
    (((bits &&& (1 <<< off)) == 0) == (count == 0)) = true ↔
      bits.toNat.testBit off.toNat = decide (0 < count.toNat) := by
  have z : count = 0 ↔ count.toNat = 0 := by rw [← UInt32.toNat_inj];rfl
  rw [beq_iff_eq,Bool.eq_iff_iff,beq_iff_eq,masked bits off h,beq_iff_eq,z]
  cases bits.toNat.testBit off.toNat <;> simp <;> omega

theorem zero (s : SvmState) (x : Ptr) :
    value s x = 0 ↔ signed (value s x) = 0 := by
  have := size s x
  unfold signed
  split <;> omega

theorem neg (s : SvmState) (x : Ptr) :
    2^127 ≤ value s x ↔ signed (value s x) < 0 := by
  have := size s x
  unfold signed
  split <;> omega

theorem consistent (s t : SvmState) (p m whole : Ptr) :
    Tick.consistent p m s = .ok () t ↔ Venue.Tick.consistent (cell s p whole) = true ∧
      direction (cell s p whole) (signed (value s (m+27))) ∧ t = s := by
  have count : s.readU32 p = 0 ↔ (s.readU32 p).toNat = 0 := by rw [← UInt32.toNat_inj];rfl
  have gen : 0 < s.readU64 (p+4) ↔ 0 < (s.readU64 (p+4)).toNat :=
    UInt64.lt_iff_toNat_lt
  rw [Tick.consistent,CollectSequence.bind (show loadU32 p 0 s = .ok (s.readU32 p) s by
    simp only [loadU32,rawLoadU32,UInt64.add_zero])]
  unfold direction cell Venue.Tick.consistent
  by_cases empty : s.readU32 p = 0
  · rw [ite_eq_left (beq_iff_eq.mpr empty),CollectSequence.bind (WideOperation.zero s _),
      CollectSequence.bind (WideOperation.zero s _),CollectSequence.bind (WideOperation.zero s _)]
    simp only [require_ok_iff,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,
      count.mp empty,zero s (p+12),zero s (p+28)]
    simp
  · have nc := mt count.mpr empty
    rw [ite_eq_right (mt beq_iff_eq.mp empty),CollectSequence.bind
      (show loadU64 p 4 s = .ok (s.readU64 (p+4)) s by rfl),
      CollectSequence.bind (WideOperation.zero s _),CollectSequence.bind (WideOperation.sign s _),
      CollectSequence.bind (WideOperation.sign s _)]
    have sign : decide (2^127 ≤ value s (p+12)) = decide (2^127 ≤ value s (m+27)) ↔
        (signed (value s (p+12)) < 0 ↔ signed (value s (m+27)) < 0) := by
      rw [Bool.eq_iff_iff,decide_eq_true_eq,decide_eq_true_eq,neg,neg]
    simp only [require_ok_iff,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,
      Bool.not_eq_true',decide_eq_false_iff_not,zero s (p+12),gt_iff_lt,gen,
      sign,and_assoc]
    simp [nc,and_assoc]

end Program.TickCellGuard
