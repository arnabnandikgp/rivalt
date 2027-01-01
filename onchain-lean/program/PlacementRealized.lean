import PlacementPortionEq

namespace Program.PlacementRealized
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementCostModel (signed)
open PlacementPortion (allocated)
open Rivalt.Risk (Leg)
open Portfolio (quantum validLeg)
open PlacementPreview (realized)
variable {l : Leg} {qty : Int} {short : Bool}

/-- With an integral price limit the execution for each closed
lot is exact, including when the incoming order crosses through zero. -/
theorem execution (qty : Int) (m k : Nat) (positive : qty ≠ 0) (buy : Bool)
    (direction : buy = true ↔ 0 < qty) :
    (-(qty*((m : Int)*quantum)) * k) / ((qty.natAbs : Int)*quantum) =
      (if buy then -((k : Int)*m) else (k : Int)*m) := by
  have pos : (qty.natAbs : Int)*quantum ≠ 0 := by unfold quantum;omega
  have eq : -(qty*((m : Int)*quantum)) * k =
      (if buy then -((k : Int)*m) else (k : Int)*m) * ((qty.natAbs : Int)*quantum) := by
    cases buy
    · have h : (qty.natAbs : Int) = -qty := by simp at direction;omega
      simp only [h,Bool.false_eq_true,ite_false,Int.neg_mul,Int.mul_neg]
      ac_rfl
    · have h : (qty.natAbs : Int) = qty := by simp at direction;omega
      simp only [h,ite_true,Int.neg_mul]
      ac_rfl
  rw [eq,Int.mul_ediv_cancel _ pos]

theorem close (valid : validLeg l = true) (side : short = true ↔ l.q < 0)
    (opposite : l.q * qty < 0) (m : Nat) :
    let k := min qty.natAbs l.q.natAbs
    realized l qty ((m : Int)*quantum) =
      (if short then -((k : Int)*m) else (k : Int)*m) * quantum -
        allocated l.basis k l.q.natAbs short := by
  have prior : l.q ≠ 0 := by intro eq;rw [eq,Int.zero_mul] at opposite;omega
  have size : qty ≠ 0 := by intro eq;rw [eq,Int.mul_zero] at opposite;omega
  have sign : short = true ↔ 0 < qty := by
    rw [side]
    constructor
    · intro neg
      apply Classical.byContradiction
      intro no
      have := Int.mul_nonneg_of_nonpos_of_nonpos (show l.q ≤ 0 by omega) (show qty ≤ 0 by omega)
      omega
    · intro pos
      apply Classical.byContradiction
      intro no
      have := Int.mul_nonneg (show 0 ≤ l.q by omega) (show 0 ≤ qty by omega)
      omega
  have h := ((CollectLeg.valid _).mp valid).2.2.2
  rw [ite_eq_right prior] at h
  have align := h.2.2.2.2.1
  have basis := side.trans h.1.symm
  intro k
  have split : min (qty.natAbs : Int) (l.q.natAbs : Int) = (k : Int) := by unfold k;omega
  dsimp only [realized]
  rw [ite_eq_left opposite,split,execution qty m k size short sign,
    PlacementPortionEq.cost _ _ _ (by omega) align basis,Int.add_mul]
  simp only [Int.neg_mul]
  omega

end Program.PlacementRealized
