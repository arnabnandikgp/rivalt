import BankIndexTotals

namespace Program.BankIndexRoom
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Rivalt.Risk BankTable
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key}
    {before after : Raw} {leg : Leg} {mid : UInt32} {delta : Int}
open BankIndexRow BankIndexLeg Portfolio

theorem bound {x limit : Int} : within x limit = true ↔ x.natAbs ≤ limit ∧ 0 ≤ limit := by
  simp only [within,Bool.and_eq_true,decide_eq_true_eq]
  omega

/- The index can move without rewriting any position. Realizing it later
still requires the new pending coefficient to fit the position limits. -/
theorem valid {r : Row} (ok : Portfolio.valid r = true) (idx : within (r.index + delta) priceLimit = true) :
    Portfolio.valid {r with index := r.index + delta} = true ↔
      within (pending r - r.leg.q * delta) coefficientLimit = true := by
  have eq : pending {r with index := r.index + delta} = pending r - r.leg.q * delta := by
    simp only [pending,Int.mul_add];omega
  simp only [Portfolio.valid,Bool.and_eq_true] at ok ⊢
  rw [eq]
  grind

theorem exactRoom (h : Move before after delta)
    (ok : Portfolio.valid (value before mid leg) = true) (idx : (int after 181 16).natAbs ≤ 10^21) :
    Portfolio.valid (value after mid leg) = true ↔
      within (pending (value before mid leg) - leg.q * delta) coefficientLimit = true := by
  have pass : within ((value before mid leg).index + delta) priceLimit = true := by
    rw [value,← h.index,bound]
    exact ⟨by unfold priceLimit;omega,by decide⟩
  rw [shifted h]
  exact BankIndexRoom.valid ok pass

theorem magnitude (size : leg.q.natAbs ≤ 100000000) (step : delta.natAbs ≤ 10^21) :
    (leg.q * delta).natAbs ≤ 10^29 := by
  rw [Int.natAbs_mul]
  have out := Nat.mul_le_mul size step
  exact out

theorem room (h : Move before after delta)
    (ok : Portfolio.valid (value before mid leg) = true) (idx : (int after 181 16).natAbs ≤ 10^21)
    (step : delta.natAbs ≤ 10^21)
    (space : (pending (value before mid leg)).natAbs + 10^29 ≤ 10^32) :
    Portfolio.valid (value after mid leg) = true := by
  apply (exactRoom h ok idx).mpr
  have size : leg.q.natAbs ≤ 100000000 := by
    simp only [Portfolio.valid,value,validLeg,Bool.and_eq_true,bound] at ok
    omega
  have limit := magnitude size step
  rw [bound,coefficientLimit]
  omega

end Program.BankIndexRoom
