import CohortCloseBoundSum

namespace Program.CohortCloseBoundReceipt
open ReceiptFinalHistorical
variable {r : OrderRule.Row} {m : Int × Int} {xs : List (Int × Int)}

/-- A precise claim on the supplied frozen membership. Quantity, weight,
count, the common side and each historical tick must all agree. -/
def Matches (r : OrderRule.Row) (xs : List (Int × Int)) :=
  xs.length = members r ∧
  CohortCloseBoundTerms.quantity xs = qty r ∧ CohortCloseBoundTerms.weight xs = weight r ∧
  ∀ m ∈ xs, CohortCloseBoundTerms.Member (decide (0 < qty r)) (lower r) (upper r) m

def positive (r : OrderRule.Row) (xs : List (Int × Int)) :=
  CohortCloseBoundTerms.claims (mark r) xs
def negative (r : OrderRule.Row) (xs : List (Int × Int)) :=
  CohortCloseBoundTerms.losses (mark r) xs

theorem notFlat (valid : committed r) : qty r ≠ 0 := by
  obtain ⟨pos,_,le,_⟩ := valid.2.1
  omega

theorem allBreached (valid : committed r) (all : Matches r xs) :
    ∀ m ∈ xs, CohortCloseBoundTerms.Breached (mark r) (price r * maintenance r) m := by
  intro m mem
  apply CohortCloseBoundTerms.breached _ (all.2.2.2 m mem)
  have breach := valid.2.2.1.2
  have nz := notFlat valid
  simp only [CohortCloseBoundTerms.Full,CohortCloseBoundTerms.upper,decide_eq_true_eq]
  split <;> split at breach <;> first | exact breach | omega

theorem totals (valid : committed r) (all : Matches r xs) :
    positive r xs - negative r xs = equity r ∧ 0 ≤ positive r xs ∧ 0 ≤ negative r xs ∧
    positive r xs ≤ max (top r) 0 ∧ negative r xs ≤ max (-bottom r) 0 := by
  obtain ⟨_,q,w,membersOK⟩ := all
  obtain ⟨eq,nonneg,loss⟩ := CohortCloseBoundTerms.signedSum (mark r) xs
  have value := valid.2.2.2.1.2.1
  rw [q,w,← value] at eq
  refine ⟨eq,nonneg,loss,?_⟩
  have limits := CohortCloseBoundSum.aggregate membersOK q (mark r)
  have nz := notFlat valid
  unfold positive negative top bottom
  by_cases neg : qty r < 0
  · have long : ¬ 0 < qty r := by omega
    simp only [CohortCloseBoundTerms.units,CohortCloseBoundTerms.lower,
      CohortCloseBoundTerms.upper,neg,long,decide_false,ite_true,ite_false,
      Bool.false_eq_true,Int.neg_mul,Int.mul_sub] at limits ⊢
    omega
  · have long : 0 < qty r := by omega
    simpa only [CohortCloseBoundTerms.units,CohortCloseBoundTerms.lower,
      CohortCloseBoundTerms.upper,neg,long,decide_true,ite_true,ite_false,Int.mul_sub] using limits

theorem bounded (valid : committed r) (all : Matches r xs) :
    positive r xs ≤ claims r ∧ negative r xs ≤ deficit r ∧
    (exactDeficit r → negative r xs = deficit r ∧ positive r xs = claims r) := by
  obtain ⟨sum,pos,neg,hi,lo⟩ := totals valid all
  have raw := valid.2.2.2.1.2.2.2.2.1
  unfold bounds at raw
  unfold exactDeficit
  split at raw
  · omega
  split at raw <;> omega

end Program.CohortCloseBoundReceipt
