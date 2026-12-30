import LaneEndArithmetic

namespace Program.LaneEndSigns
open LeanSVM Owner

open LeanSVM.Verify Venue Wire CashWire OwnerImage
open LaneEndWire LaneEndRule
open ActivateProof (pair)

variable {s : SvmState} {m l p : Ptr} {ma lane pos budget : Raw}
    {prior seq : Nat} {ledger : LaneEndCredit.Ledger}

theorem pairZero (lo hi : UInt64) :
    pair lo hi = 0 ↔ lo = 0 ∧ hi = 0 := by
  have := lo.toNat_lt
  have := hi.toNat_lt
  simp only [pair,← UInt64.toNat_inj,UInt64.toNat_zero]
  split <;> omega

theorem pairSign (lo hi : UInt64) :
    0 ≤ pair lo hi ↔ hi < 0x8000000000000000 := by
  have := lo.toNat_lt
  have := hi.toNat_lt
  rw [UInt64.lt_iff_toNat_lt,show (0x8000000000000000:UInt64).toNat = 2^63 by rfl]
  simp only [pair]
  split <;> omega

theorem singleZero (n : UInt64) : n.toBitVec.toInt = 0 ↔ n = 0 := by
  have := n.toNat_lt
  rw [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec,← UInt64.toNat_inj,UInt64.toNat_zero]
  split <;> omega

def allowed (t th f fh : UInt64) :=
  th < 0x8000000000000000 && fh < 0x8000000000000000 &&
    (th != 0 || fh != 0 || t != 0 || f != 0)

theorem positive (t th f fh : UInt64) :
    allowed t th f fh = true ↔
      0 ≤ pair t th ∧ 0 ≤ pair f fh ∧ (0 < pair t th ∨ 0 < pair f fh) := by
  have hp (x y : Int) : (0 ≤ x ∧ 0 ≤ y ∧ (0 < x ∨ 0 < y)) ↔
      0 ≤ x ∧ 0 ≤ y ∧ ¬(x = 0 ∧ y = 0) := by omega
  rw [hp,pairSign,pairSign,pairZero,pairZero]
  simp only [allowed,Bool.and_eq_true,decide_eq_true_eq,Bool.or_eq_true,bne_iff_ne]
  grind

theorem wordNat (r : Raw) (i : Nat) : (word r i).toNat = Wire.read r.data i 8 := by
  exact Nat.mod_eq_of_lt (OwnerDelegate.readBound _ _ _)

theorem wordZero (r : Raw) (i : Nat) : word r i = 0 ↔ Wire.read r.data i 8 = 0 := by
  rw [← UInt64.toNat_inj,wordNat,UInt64.toNat_zero]

end Program.LaneEndSigns
