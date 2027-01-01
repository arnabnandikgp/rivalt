import ReceiptFinalHistorical

namespace Program.CohortCloseBoundTerms
variable {long : Bool} {lo hi y required q : Int} {m : Int × Int} {xs : List (Int × Int)}

/-- The second coordinate is the exact frozen weight, including funded
fractions. The upper endpoint is excluded on either side. -/
def Member (long : Bool) (lo hi : Int) (m : Int × Int) :=
  if long then 0 < m.1 ∧ m.1 * lo ≤ m.2 ∧ m.2 < m.1 * hi
  else m.1 < 0 ∧ m.1 * hi < m.2 ∧ m.2 ≤ m.1 * lo

def units (long : Bool) (q : Int) := if long then q else -q
def upper (long : Bool) (lo hi y : Int) := if long then y-lo else hi-y
def lower (long : Bool) (lo hi y : Int) := if long then y-hi else lo-y
def equity (y : Int) (m : Int × Int) := m.1*y - m.2
def quantity (xs : List (Int × Int)) := (xs.map Prod.fst).sum
def weight (xs : List (Int × Int)) := (xs.map Prod.snd).sum
def claims (y : Int) (xs : List (Int × Int)) :=
  (xs.map (fun m => max (equity y m) 0)).sum
def losses (y : Int) (xs : List (Int × Int)) :=
  (xs.map (fun m => max (-equity y m) 0)).sum

/-- Here y is price minus funding index, required is price times
maintenance basis points. Equality is a breach under normal maintenance. -/
def Full (long : Bool) (lo hi y required : Int) :=
  upper long lo hi y * 10000 ≤ required

def Breached (y required : Int) (m : Int × Int) :=
  equity y m * 10000 ≤ (m.1.natAbs : Int) * required

theorem edge (ok : Member long lo hi m) (y : Int) :
    units long m.1 = (m.1.natAbs : Int) ∧ 0 < units long m.1 ∧
    units long m.1 * lower long lo hi y ≤ equity y m ∧
    equity y m ≤ units long m.1 * upper long lo hi y := by
  cases long <;> simp only [Member,units,lower,upper,equity,Bool.false_eq_true,
    ite_false,ite_true,Int.neg_mul,Int.mul_sub] at * <;> omega

theorem breached (h : Full long lo hi y required) (ok : Member long lo hi m) :
    Breached y required m := by
  obtain ⟨abs,pos,_,limit⟩ := edge ok y
  have le := Int.mul_le_mul_of_nonneg_left h (Int.le_of_lt pos)
  rw [← Int.mul_assoc] at le
  rw [Breached,← abs]
  omega

theorem signedSum (y : Int) (xs : List (Int × Int)) :
    claims y xs - losses y xs = quantity xs * y - weight xs ∧
    0 ≤ claims y xs ∧ 0 ≤ losses y xs := by
  induction xs with
  | nil => simp [claims,losses,quantity,weight]
  | cons m xs ih =>
    simp only [claims,losses,quantity,weight,List.map_cons,List.sum_cons,Int.add_mul,equity] at *
    omega

end Program.CohortCloseBoundTerms
