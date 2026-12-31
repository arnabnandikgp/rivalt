import PlacementPortion

namespace Program.PlacementPortionEq
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementPortion (numerator allocated)
open Portfolio (quantum)
variable {v : Int} {n : Nat} {short : Bool}

theorem scaled (x : Int) (n : Nat) : x*quantum / ((n : Int)*quantum) = x / n := by
  rw [Int.mul_comm (n : Int),← Int.ediv_ediv_of_nonneg (show 0 ≤ quantum by decide),
    Int.mul_ediv_cancel _ (by decide : quantum ≠ 0)]

theorem ceil (x n : Nat) (live : 0 < n) :
    -(-(x : Int) / n) = ((x / n : Nat) : Int) + if x % n = 0 then 0 else 1 := by
  simp only [Int.neg_ediv,Int.natCast_ediv,Int.natCast_dvd_natCast,Nat.dvd_iff_mod_eq_zero,
    Int.sign_eq_one_of_pos (by omega : 0 < (n : Int))]
  omega

theorem cost (v : Int) (k n : Nat) (live : 0 < n) (align : v.natAbs % 1000000 = 0)
    (sign : short = true ↔ v < 0) :
    allocated v k n short = -((-v * (k : Int)) / ((n : Int)*quantum)) * quantum := by
  let x := numerator v k
  have amount : (x : Int)*quantum = (v.natAbs : Int)*k := by
    have eq : v.natAbs / 1000000 * 1000000 = v.natAbs :=
      Nat.div_mul_cancel (Nat.dvd_of_mod_eq_zero align)
    have a : ((v.natAbs/1000000 : Nat) : Int)*quantum = (v.natAbs : Int) := by
      change ((v.natAbs/1000000 : Nat) : Int) * ((1000000 : Nat) : Int) = _
      rw [← Int.natCast_mul,eq]
    rw [show x = v.natAbs/1000000*k by rfl,Int.natCast_mul,
      Int.mul_assoc,Int.mul_comm (k : Int),← Int.mul_assoc,a]
  cases short
  · have nonnegative : (v.natAbs : Int) = v := by simp at sign;omega
    rw [nonnegative] at amount
    have negative : -v * (k : Int) = -(x : Int) * quantum := by
      rw [Int.neg_mul,Int.neg_mul,amount]
    rw [negative,scaled,ceil x n live]
    rfl
  · have negative : (v.natAbs : Int) = -v := by simp at sign;omega
    rw [negative] at amount
    rw [← amount,scaled,← Int.natCast_ediv]
    rfl

end Program.PlacementPortionEq
