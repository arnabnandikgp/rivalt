import BankGovern

namespace Program.BankGovernRole
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority
open BankRetain BankRegion BankWidth OwnerEvents
variable {x y z : Raw} {event : Bytes} {writes : Nat → Prop}
open BankGovern

theorem role (h : BankAccess.Role s p xs len e) :
    Result s p xs len e (Govern.entry p s) := by
  have agree := GovernRenew.receipt (BankAccess.link h)
  have payload : GovernArgs.arguments (message s p xs len) = (message s p xs len).take 16 := by
    unfold GovernArgs.arguments
    rw [h.tag]
    rfl
  rw [← payload] at agree
  cases step : Govern.entry p s with
  | err code t =>
    rw [step] at agree
    refine ⟨?_,agree.2.1⟩
    rw [four h.count]
    exact refused agree.1
  | ok v t =>
    rw [step] at agree
    obtain ⟨out,rule,eff⟩ := agree
    obtain ⟨keep,read⟩ := BankWindows.one h.core.table h.count (BankGovWidth.four rule) eff
    rw [← h.count] at keep
    obtain ⟨g,c,d⟩ := inputs keep (by rw [h.count];decide)
    refine ⟨keep,[],?_,?_⟩
    · rw [four h.count,four h.count,g,c,d,read]
      exact (GovernContract.all ..).mpr rule
    · rw [OwnerTriple.noneLogged]
      exact eff.quiet

end Program.BankGovernRole
