import MakerQuoteSlope

namespace Program.MakerQuoteSkew
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
/- Discrete inventory potential. The lot at the boundary of two
inventory bands still pays the marginal rate of the previous band. -/
def total (step d : Nat) :=
  let q := d/step
  step*q*(q-1)/2 + q*(d%step)

def change (step : Nat) (z : Int) : Int :=
  if 0 ≤ z then ↑(z.toNat/step) else -↑((-z-1).toNat/step)

theorem form {s r d q : Nat} (pos : 0 < s) (size : r < s) (eq : d = r + q*s) :
    total s d = s*q*(q-1)/2 + q*r := by
  simp only [total,eq,Nat.add_mul_div_right _ _ pos,Nat.div_eq_of_lt size,Nat.zero_add,
    Nat.add_mul_mod_self_right,Nat.mod_eq_of_lt size]

theorem unit {s : Nat} (pos : 0 < s) (d : Nat) :
    total s (d+1) = total s d + d/s := by
  have m := Nat.mod_lt d pos
  have e := Nat.div_add_mod d s
  rw [Nat.mul_comm s] at e
  by_cases carry : d%s+1 = s
  · have eq : d+1 = 0+(d/s+1)*s := by rw [Nat.add_mul,Nat.one_mul];omega
    rw [form pos pos eq,Nat.mul_zero,Nat.add_zero,Nat.add_sub_cancel,MakerQuoteArea.triangle]
    have mul : s*(d/s) = (d/s)*(d%s) + d/s := by
      rw [Nat.mul_comm s,← Nat.mul_succ,Nat.succ_eq_add_one,carry]
    simp only [total]
    rw [mul,Nat.add_assoc]
  · rw [form pos (show d%s+1 < s by omega) (show d+1 = d%s+1+(d/s)*s by omega)]
    rw [Nat.mul_succ]
    exact (Nat.add_assoc _ _ _).symm

theorem difference {s : Nat} (pos : 0 < s) (z : Int) :
    (total s (z+1).natAbs : Int) - total s z.natAbs = change s z := by
  unfold change
  split
  · rw [show (z+1).natAbs = z.natAbs+1 by omega,unit pos]
    rw [show z.toNat = z.natAbs by omega]
    omega
  · rw [show z.natAbs = (z+1).natAbs+1 by omega,unit pos]
    rw [show (-z-1).toNat = (z+1).natAbs by omega]
    omega

theorem monotone {z w : Int} (s : Nat) (le : z ≤ w) : change s z ≤ change s w := by
  unfold change
  split <;> split
  · exact Int.ofNat_le.mpr (Nat.div_le_div_right (by omega))
  · omega
  · exact Int.le_trans (Int.neg_nonpos_of_nonneg (Int.natCast_nonneg _)) (Int.natCast_nonneg _)
  · exact Int.neg_le_neg (Int.ofNat_le.mpr (Nat.div_le_div_right (by omega)))

end Program.MakerQuoteSkew
