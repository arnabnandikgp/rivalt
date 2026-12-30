import RestingBook

namespace Program.RestingShare
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RestingCalc (share)
variable {risk left placed : UInt64} {n a b c d : Nat}

/-- Mathematical ceiling of the share still owed, recomputed
from the original basis and current remaining lots. -/
def due (r l d : Nat) := (r*l + (d-1)) / d

theorem bound (pos : 0 < d) : due a b d ≤ n ↔ a*b ≤ n*d := by
  rw [due,Nat.div_le_iff_le_mul pos]
  omega

theorem least (pos : 0 < d) :
    a*b ≤ due a b d*d ∧ (0 < due a b d → (due a b d-1)*d < a*b) := by
  refine ⟨(bound pos).mp (Nat.le_refl _),?_⟩
  intro nz
  exact Nat.lt_of_not_ge (fun h => by have := (bound pos).mpr h;omega)

theorem reduced (pos : 0 < d) (le : b ≤ c) : due a b d ≤ due a c d :=
  (bound pos).mpr (Nat.le_trans (Nat.mul_le_mul_left _ le) (least pos).1)

theorem original (pos : 0 < d) (le : b ≤ d) : due a b d ≤ a :=
  (bound pos).mpr (Nat.mul_le_mul_left _ le)

theorem split (pos : 0 < d) :
    due a b d = a/d*b + (a%d*b + (d-1))/d := by
  have expand : a*b + (d-1) = (a%d*b + (d-1)) + d*(a/d*b) := by
    calc
      _ = (d*(a/d) + a%d)*b + (d-1) := by rw [Nat.div_add_mod]
      _ = _ := by rw [Nat.add_mul,Nat.mul_assoc];omega
  rw [due,expand,Nat.add_mul_div_left _ _ pos,Nat.add_comm]

theorem residual (pos : 0 < d) (limit : d ≤ 100000000) (le : b ≤ d) :
    a%d*b + (d-1) < 2^64 := by
  have rem := Nat.mod_lt a pos
  have prod := Nat.mul_le_mul (show a%d ≤ 100000000 by omega) (show b ≤ 100000000 by omega)
  omega

theorem exactShare (pos : 0 < placed.toNat) (limit : placed.toNat ≤ 100000000)
    (le : left.toNat ≤ placed.toNat) :
    (share risk left placed).toNat = due risk.toNat left.toNat placed.toNat := by
  have fit := residual (a := risk.toNat) pos limit le
  have hi := original (a := risk.toNat) pos le
  have max := risk.toNat_lt
  rw [split pos] at hi ⊢
  have whole : (risk / placed * left).toNat = risk.toNat/placed.toNat*left.toNat := by
    rw [UInt64.toNat_mul,UInt64.toNat_div,Nat.mod_eq_of_lt (Nat.lt_of_le_of_lt
      (Nat.le_trans (Nat.le_add_right _ _) hi) max)]
  have rem : (risk % placed * left).toNat = risk.toNat%placed.toNat*left.toNat := by
    rw [UInt64.toNat_mul,UInt64.toNat_mod,Nat.mod_eq_of_lt (by omega)]
  have tail : (placed - 1).toNat = placed.toNat - 1 :=
    u64_sub_toNat_noWrap (by exact pos)
  have extra : ((risk % placed * left + (placed - 1)) / placed).toNat =
      (risk.toNat%placed.toNat*left.toNat + (placed.toNat-1))/placed.toNat := by
    rw [UInt64.toNat_div,u64_add_toNat_noWrap (by rw [rem,tail];exact fit),rem,tail]
  rw [share,u64_add_toNat_noWrap (by rw [whole,extra];omega),whole,extra]

end Program.RestingShare
