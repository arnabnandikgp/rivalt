import BankHeldInterval

namespace Program.BankCloseValue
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

/- The event contains the signed quotient, discarded remainder and
denominator. Read the actual updated index from the post-bank as well. -/
structure Settled (s t : SvmState) (c : RiskWire.Clock) (market risk fund prev riskAfter : Raw)
    (y : Int × Nat) : Prop where
  due : FundFinalPlan.DecisionOk c risk fund prev y
  applied : int riskAfter 181 16 = int risk 181 16 + (FundFinalPlan.delta risk fund y).ticks
  limit : (int riskAfter 181 16).natAbs ≤ 10^21
  delta : (FundFinalPlan.delta risk fund y).ticks.natAbs ≤ 10^21
  remainder : (FundFinalPlan.delta risk fund y).remainder.natAbs <
    (FundFinalPlan.delta risk fund y).denominator
  event : traceOf t = traceOf (OwnerTriple.logged s
    [FundFinalPlan.event c market risk fund y (FundRisk.seq risk)])

theorem index (width : risk.data.length = 243)
    (bound : Portfolio.within (FundFinalPlan.index risk fund y) Epoch.scale = true)
    (out : riskAfter.data = (FundFinalPlan.risk risk fund y (FundRisk.seq risk)).data) :
    int riskAfter 181 16 = FundFinalPlan.index risk fund y ∧ (int riskAfter 181 16).natAbs ≤ 10^21 := by
  have fieldAt := (BankFinalizeWords.fields risk fund y (FundRisk.seq risk) width).1
  have same : field riskAfter 181 16 = enc 16 (FundFinalPlan.index risk fund y) := by
    rw [field,out];exact fieldAt
  simp only [Portfolio.within,Epoch.scale,Bool.and_eq_true,decide_eq_true_eq] at bound
  have eq := BankSampleValue.signed same (by omega)
  exact ⟨eq,by rw [eq];omega⟩

theorem settled (h : BankFundRuntime.Finalizer s p xs len e keys)
    (cfg : BankFundRuntime.Configured s p xs len) (n : xs.length ≠ 8)
    (ok : Fund.entry p s = .ok () t) :
    Settled s t e.clock (row s p xs 1) (row s p xs 2) (row s p xs 3) (row s p xs 4)
      (row t p xs 2) (FundEpoch.total (row s p xs 2) (row s p xs 3) (row s p xs 4)) := by
  obtain ⟨⟨sel,_,_,valid⟩,_,out⟩ := BankFinalDecision.accepted h cfg n ok
  have sz := sel.2.1
  subst len
  have body := BankFinalDecision.requires h sel ok
  have cfgOk := cfg sel body
  have link := BankFinalize.linked (BankFundRuntime.links h sel body) cfgOk
  obtain ⟨_,_,due,bound,_⟩ := valid
  obtain ⟨applied,limit⟩ := index link.im.asize bound out.risk
  obtain ⟨step,remainder,_⟩ := FundFinalPlan.bounds due cfgOk
  exact ⟨due,applied,limit,step,remainder,out.event⟩

end Program.BankCloseValue
