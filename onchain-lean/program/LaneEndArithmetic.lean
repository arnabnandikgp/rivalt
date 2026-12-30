import LaneEnd
import LaneEndReceipt

namespace Program.LaneEndArithmetic
open LeanSVM Owner

open LaneEndCredit

/-- This is the exact path in LaneEndPay.release, including the division
before addition. The lane word need not itself be below one atom. -/
theorem splitWord (prior fraction : UInt64) (ok : prior.toNat < unit) :
    let small := fraction % 1000000000000 + prior
    let atoms := fraction / 1000000000000 + small / 1000000000000
    atoms.toNat = carry prior.toNat fraction.toNat ∧
    (small % 1000000000000).toNat = retained prior.toNat fraction.toNat ∧
    small.toNat = fraction.toNat % unit + prior.toNat := by
  have hf := fraction.toNat_lt
  unfold unit at ok
  simp only [UInt64.toNat_mod,UInt64.toNat_add,UInt64.toNat_div,
    show (1000000000000:UInt64).toNat = 1000000000000 by rfl,carry,retained,unit]
  omega

theorem allocation (active fees pool amount : UInt64) :
    (active <= 1000000000000000 && fees <= 1000000000000000-active &&
      pool <= 1000000000000000-active-fees && amount <= pool) = true ↔
      active.toNat+fees.toNat+pool.toNat ≤ limit ∧ amount.toNat ≤ pool.toNat := by
  simp only [Bool.and_eq_true,decide_eq_true_eq]
  have value : (1000000000000000:UInt64).toNat = limit := rfl
  by_cases a : active ≤ 1000000000000000
  · have x := UInt64.toNat_sub_of_le _ _ a
    by_cases b : fees ≤ 1000000000000000-active
    · have y := UInt64.toNat_sub_of_le _ _ b
      rw [and_iff_right (And.intro a b),UInt64.le_iff_toNat_le,y,x,value,
        UInt64.le_iff_toNat_le (a := amount)]
      rw [UInt64.le_iff_toNat_le,x,value] at b
      rw [UInt64.le_iff_toNat_le,value] at a
      omega
    · rw [UInt64.le_iff_toNat_le,x,value] at b
      rw [UInt64.le_iff_toNat_le,value] at a
      simp only [UInt64.le_iff_toNat_le,x,value]
      omega
  · have bad := a
    rw [UInt64.le_iff_toNat_le,value] at bad
    simp only [a,false_and,false_iff]
    omega

end Program.LaneEndArithmetic
