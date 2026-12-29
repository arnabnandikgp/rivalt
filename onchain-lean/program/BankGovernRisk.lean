import BankGovernMarket

namespace Program.BankGovernRisk
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority
open BankRetain BankRegion BankWidth OwnerEvents
variable {x y z : Raw} {event : Bytes} {writes : Nat → Prop}
open BankGovern

theorem maintenance (h : BankRisk.Risk s p xs len e) :
    Result s p xs len e (Govern.entry p s) := by
  have agree := GovernCommit.receipt (BankRisk.link h)
  have payload : GovernArgs.arguments (message s p xs len) = (message s p xs len).take 18 := by
    unfold GovernArgs.arguments
    rw [h.tag]
    rfl
  rw [← payload] at agree
  cases step : Govern.entry p s with
  | err code t =>
    rw [step] at agree
    refine ⟨?_,agree.2.1⟩
    rw [six h.count]
    exact refused agree.1
  | ok v t =>
    rw [step] at agree
    obtain ⟨market,state,snapshot,log,rule,eff⟩ := agree
    obtain ⟨ms,us,asize⟩ := BankGovWidth.six rule
    obtain ⟨keep,m,u,a⟩ := BankWindows.three h.market.core.table h.count ms us asize eff
    rw [← h.count] at keep
    obtain ⟨g,c,d⟩ := inputs keep (by rw [h.count];decide)
    refine ⟨keep,[log],?_,eff.trace⟩
    rw [six h.count,six h.count,g,c,d,m,u,a]
    exact (GovernContract.all ..).mpr rule

end Program.BankGovernRisk
