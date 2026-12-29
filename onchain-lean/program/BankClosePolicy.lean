import BankCloseValue

namespace Program.BankClosePolicy
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority BankSampleForm BankSampleRuntime
open BankSampleDecision BankSampleProgress FundSampleData FundSampleHost FundingWire
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {keys keys' : Nat → Key} {post x a f : Raw} {ix : Bytes}
    {now seq : UInt64} {price : Epoch.Quotient} {y : Int × Nat}
open BankSampleInterval
variable {prior next : Raw} {start stop finish : Int}
open BankHeldInterval
variable {market risk fund prev riskAfter : Raw} {c : RiskWire.Clock}
open BankCloseValue

def Payable (risk fund : Raw) (y : Int × Nat) :=
  4*(config fund).seconds ≤ 5*y.2 ∧ validMark fund (FundFinalPlan.close risk) = true

abbrev Clipped (fund : Raw) (y : Int × Nat) :=
  y.1.natAbs*10000 > (config fund).cap * (8*y.2*10^21)

def numerator (fund : Raw) (y : Int × Nat) :=
  let weight : Int := if Clipped fund y then y.1.sign * (config fund).cap else y.1
  weight * FundDecision.price fund * 1000000 * (config fund).seconds

def divisor (fund : Raw) (y : Int × Nat) :=
  (if Clipped fund y then 10000 else 8*y.2*10^21) * 3600

variable (h : Settled s t c market risk fund prev riskAfter y)
include h

theorem paid (yes : Payable risk fund y) :
    let q := FundFinalPlan.delta risk fund y
    q.denominator = divisor fund y ∧
    (q.denominator : Int) * (int riskAfter 181 16 - int risk 181 16) + q.remainder = numerator fund y ∧
    q.remainder.natAbs < q.denominator := by
  have covered := (FundSettlement.covered ..).mpr yes
  have delta : FundFinalPlan.delta risk fund y = Epoch.divide (numerator fund y) (divisor fund y) := by
    unfold FundFinalPlan.delta FundDecision.due FundSettlement.amount
    rw [ite_eq_left covered]
    rfl
  have bound := h.remainder
  rw [delta] at bound
  have pos : 0 < divisor fund y := Nat.lt_of_le_of_lt (Nat.zero_le _) bound
  have fraction := Epoch.exactFraction (numerator fund y) _ pos
  have move : int riskAfter 181 16 - int risk 181 16 = (FundFinalPlan.delta risk fund y).ticks :=
    by rw [h.applied];omega
  rw [move,delta]
  exact ⟨rfl,fraction⟩

theorem missed (no : ¬ Payable risk fund y) :
    FundFinalPlan.close risk + (config fund).grace ≤ c.time.toNat ∧
      int riskAfter 181 16 = int risk 181 16 ∧ FundFinalPlan.delta risk fund y = ⟨0,0,1⟩ := by
  have reason : FundSettlement.why (config fund) y.2 (validMark fund (FundFinalPlan.close risk)) ≠ 0 :=
    fun yes => no ((FundSettlement.covered ..).mp yes)
  have zero : FundFinalPlan.delta risk fund y = ⟨0,0,1⟩ := by
    unfold FundFinalPlan.delta FundDecision.due FundSettlement.amount
    rw [ite_eq_right reason]
  exact ⟨h.due.2.2.1.resolve_left reason,by rw [h.applied,zero];simp,zero⟩

end Program.BankClosePolicy
