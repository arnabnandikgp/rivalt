import BankIndexSettlement

namespace Program.BankIndexLimits
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Rivalt.Risk BankTable
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key}
    {before after : Raw} {leg : Leg} {mid : UInt32} {delta : Int}
open Portfolio

theorem checkpoint (l : Leg) (q : within l.q 100000000 = true)
    {idx : Int} (h : within idx priceLimit = true) :
    within (l.q * idx) coefficientLimit = true ∧
    within (l.q * idx) (l.q.natAbs * priceLimit) = true := by
  simp only [BankIndexRoom.bound,priceLimit,coefficientLimit] at *
  have a : l.q.natAbs ≤ 100000000 := by omega
  have b : idx.natAbs ≤ 10^21 := by omega
  have c := BankIndexRoom.magnitude a b
  have d := Nat.mul_le_mul_left l.q.natAbs b
  rw [← Int.natAbs_mul] at d
  omega

theorem valid (r : Row) (admitted : Portfolio.valid r = true) :
    validLeg (settled r) = true := by
  simp only [Portfolio.valid,Bool.and_eq_true] at admitted
  obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨fields,amount⟩,_⟩,_⟩,_⟩,idx⟩,_⟩,_⟩,_⟩,_⟩ := admitted
  have q : within r.leg.q 100000000 = true := by
    simp only [validLeg,Bool.and_eq_true] at fields
    exact fields.1.1
  obtain ⟨coef,span⟩ := checkpoint r.leg q idx
  obtain ⟨size,basis,paid,trading,funding,_⟩ := settlement r
  have terms := BankIndexSettlement.terms r
  have div : (r.leg.q * r.index) % r.leg.q = 0 := by simp
  simp only [validLeg,List.all_cons,List.all_nil,Bool.and_eq_true,beq_iff_eq,
    size,basis,paid] at fields ⊢
  obtain ⟨⟨qty,base,_,oldTrade,_,_⟩,other⟩ := fields
  refine ⟨⟨qty,base,coef,?_,?_,trivial⟩,?_⟩
  · simp only [within,Bool.and_eq_true,decide_eq_true_eq,coefficientLimit] at oldTrade ⊢
    omega
  · simp only [within,Bool.and_eq_true,decide_eq_true_eq,coefficientLimit] at amount ⊢
    omega
  split <;> rename_i zero
  · rw [ite_eq_left zero] at other
    simp only [Bool.and_eq_true,beq_iff_eq] at other ⊢
    exact ⟨other.1,by rw [zero,Int.zero_mul]⟩
  · rw [ite_eq_right zero] at other
    simp only [Bool.and_eq_true,beq_iff_eq] at other ⊢
    exact ⟨⟨other.1.1,div⟩,span⟩

end Program.BankIndexLimits
