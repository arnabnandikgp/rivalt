import CohortCloseBoundTerms

namespace Program.CohortCloseBoundSum
open CohortCloseBoundTerms
variable {long : Bool} {lo hi y q : Int} {m : Int × Int} {xs : List (Int × Int)}

theorem single {x k a : Int} (pos : 0 ≤ k) (h : x ≤ k*a) :
    max x 0 ≤ k*max a 0 := by
  have z : 0 ≤ k*max a 0 := Int.mul_nonneg pos (by omega)
  have t := Int.mul_le_mul_of_nonneg_left (show a ≤ max a 0 by omega) pos
  omega

theorem caps (all : ∀ m ∈ xs, Member long lo hi m) (y : Int) :
    0 ≤ units long (quantity xs) ∧
    claims y xs ≤ units long (quantity xs) * max (upper long lo hi y) 0 ∧
    losses y xs ≤ units long (quantity xs) * max (-lower long lo hi y) 0 := by
  induction xs with
  | nil => simp [claims,losses,quantity,units]
  | cons m xs ih =>
    obtain ⟨nonneg,gain,loss⟩ := ih (fun x mem => all x (List.mem_cons_of_mem _ mem))
    obtain ⟨_,pos,le,ge⟩ := edge (all m (by simp)) y
    have paid := single (Int.le_of_lt pos) ge
    have owed := single (x:= -equity y m) (a:= -lower long lo hi y)
      (Int.le_of_lt pos) (by rw [Int.mul_neg];omega)
    have add : units long (quantity (m::xs)) = units long m.1 + units long (quantity xs) := by
      cases long <;> simp [units,quantity] <;> omega
    have pc : claims y (m::xs) = max (equity y m) 0 + claims y xs := by simp [claims]
    have nc : losses y (m::xs) = max (-equity y m) 0 + losses y xs := by simp [losses]
    rw [pc,nc,add,Int.add_mul,Int.add_mul]
    omega

theorem zeroOrGain {a k : Int} (h : 0 ≤ k) :
    k * max a 0 = max (k*a) 0 := by
  by_cases sign : 0 ≤ a
  · have := Int.mul_nonneg h sign
    rw [show max a 0 = a by omega];omega
  · have := Int.mul_le_mul_of_nonneg_left (show a ≤ 0 by omega) h
    rw [show max a 0 = 0 by omega,Int.mul_zero]
    rw [Int.mul_zero] at this
    omega

/-- Same-side membership is essential. Summing independent extremes
with opposite directions need not give an extreme of the net position. -/
theorem aggregate (all : ∀ m ∈ xs, Member long lo hi m)
    (qty : quantity xs = q) (y : Int) :
    claims y xs ≤ max (units long q * upper long lo hi y) 0 ∧
    losses y xs ≤ max (-(units long q * lower long lo hi y)) 0 := by
  obtain ⟨nonneg,pos,neg⟩ := caps all y
  rw [zeroOrGain nonneg,qty] at pos
  rw [zeroOrGain nonneg,Int.mul_neg,qty] at neg
  exact ⟨pos,neg⟩

end Program.CohortCloseBoundSum
