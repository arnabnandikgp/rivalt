import BankSamplePublish

namespace Program.BankSampleReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundSampleAdmission FundSampleRoute
open GovernInput GovernLookup BankObserved BankOriginal OwnerScratch GovernCheck
variable {s t u v : SvmState} {p q len pid mp fp xp : Ptr} {xs ys : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {post : Raw} {log : Bytes}
open BankSampleForm
open BankSampleRuntime
open BankSampleLink
open BankSampleDecision BankTrace BankAdminAttempt

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (step : SvmStep Unit) :=
  match step with
  | .err _ scratch => ¬ Request s p xs len e keys ∧ traceOf scratch = traceOf s ∧
      OwnerReceipt.visible s step = s
  | .ok _ t => Selected len (message s p xs len) ∧ BankAlias.Distinct keys xs.length ∧
      ∃ out event, Rule s p xs len e out event ∧ Result s t p xs out event

theorem quiet (h : BankObserved.Input s p xs len) (n : xs.length = 8) :
    BankFundAttempt.Quiet s (Fund.entry p) := by
  intro code t fail
  by_cases sel : Selected len (message s p xs len)
  · have size := sel.1
    subst len
    rw [FundSampleRoute.route h.wire n (BankWire.length ..) sel.2
      (BankLayout.instruction h.wire h.low).2.1] at fail
    exact BankSamplePublish.quiet _ _ _ _ fail
  rw [malformed h n sel] at fail
  cases fail
  rfl

theorem receipt (h : Sampler s p xs len e keys) (cfg : Configured s p xs len) (n : xs.length = 8) :
    Receipt s p xs len e keys (Fund.entry p s) := by
  cases step : Fund.entry p s with
  | err code scratch =>
    refine ⟨?_,quiet h.serialized n code scratch step,rfl⟩
    intro request
    obtain ⟨_,ok⟩ := (iff_request h cfg n).mpr request
    rw [step] at ok
    contradiction
  | ok result t =>
    cases result
    exact accepted h cfg n step

end Program.BankSampleReceipt
