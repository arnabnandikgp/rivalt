import CohortCloseBoundReceipt
import ReceiptMaterialRightsMath

namespace Program.CohortCloseBoundMember
open ReceiptFinalHistorical
variable {r : OrderRule.Row}

open CohortCloseBoundReceipt (Matches positive negative bounded totals)
open ReceiptMaterialRule (Bundle cost lots value credit cancelled after progressOK)
variable {b : Bundle} {done rest : List (Int × Int)}

/-- The earlier contributions must be those of the very same receipt.
A matching count alone gives no information about earlier payments. -/
structure Partition (b : Bundle) (done rest : List (Int × Int)) : Prop where
  complete : Matches b.r (done ++ (lots b,cost b)::rest)
  count : remaining b.g = rest.length + 1
  payments : (paid b.g : Int) = positive b.r done
  cancellations : (debt b.g : Int) = negative b.r done

theorem amounts (part : Partition b done rest) :
    positive b.r (done ++ (lots b,cost b)::rest) =
      (paid b.g : Int) + credit b + positive b.r rest ∧
    negative b.r (done ++ (lots b,cost b)::rest) =
      (debt b.g : Int) + cancelled b + negative b.r rest := by
  rw [part.payments,part.cancellations]
  have gain : (credit b : Int) = max (value b) 0 := by unfold credit;omega
  have loss : (cancelled b : Int) = max (-value b) 0 := by unfold cancelled;omega
  rw [gain,loss]
  simp only [positive,negative,CohortCloseBoundTerms.claims,CohortCloseBoundTerms.losses,
    List.map_append,List.map_cons,List.sum_append,List.sum_cons,
    CohortCloseBoundTerms.equity,value,Int.add_assoc,and_self]

/-- The aggregate caps cannot reject an actual member of the matched
partition at the progress guard. Other account and cash gates still apply. -/
theorem covered (valid : active b.r b.g) (part : Partition b done rest) :
    progressOK b ∧ after b = positive b.r rest - negative b.r rest ∧
    paid b.g + credit b + (positive b.r rest).toNat ≤ claims b.r ∧
    debt b.g + cancelled b + (negative b.r rest).toNat ≤ deficit b.r := by
  obtain ⟨a,c⟩ := amounts part
  obtain ⟨hi,lo,_⟩ := bounded valid.1 part.complete
  have eq := (totals valid.1 part.complete).1
  have past := valid.2.2.2.2.2.2
  have pos : 0 ≤ positive b.r rest := (CohortCloseBoundTerms.signedSum _ _).2.1
  have neg : 0 ≤ negative b.r rest := (CohortCloseBoundTerms.signedSum _ _).2.2
  have sign := (ReceiptMaterialRightsMath.split b).1
  have netEq : after b = positive b.r rest - negative b.r rest := by
    unfold after
    omega
  have cnt := part.count
  have last : remaining b.g ≠ 1 ∨ after b = 0 := by
    by_cases empty : rest = []
    · right
      rw [netEq,empty]
      rfl
    · left
      have nz : rest.length ≠ 0 := fun eq => empty (List.length_eq_zero_iff.mp eq)
      omega
  exact ⟨⟨by omega,by omega,by omega,last⟩,netEq,by omega,by omega⟩

end Program.CohortCloseBoundMember
