import BankFinalFinish

namespace Program.BankFinalReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundFinalAdmission FundFinalRoute
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {out : FundingWire.Final} {r : Raw}
open BankFinalize
open BankFinalizeResult
variable {a f x m : Raw} {c : RiskWire.Clock} {requested : Nat}
open GovernInput GovernLookup BankObserved BankOriginal
variable {d mp ap fp xp pid : Ptr}
open OwnerScratch GovernCheck BankFinalForm
open BankFinalBody
open BankFundRuntime
open BankFinalDecision BankFundAttempt

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (step : SvmStep Unit) :=
  match step with
  | .err _ scratch => ¬ Request s p xs len e keys ∧ traceOf scratch = traceOf s ∧
      OwnerReceipt.visible s step = s
  | .ok _ t => Request s p xs len e keys ∧ BankFinalizeEpoch.Progress s t p xs ∧
      Result s t p xs (FundFinalWire.output e (rows s p xs))

theorem selected (h : Finalizer s p xs 16 e keys) (cfg : Configured s p xs 16)
    (sel : Selected xs 16 (message s p xs 16)) : Quiet s (execute (slots p xs)) := by
  unfold execute
  apply thenQuiet (BankFundTrace.admission _)
  rintro ⟨⟩ t ok
  have body := required h.serialized (by have := h.room;omega) sel.1 ok
  have link := BankFinalize.linked (links h sel body) (cfg sel body)
  have check := FundFinalInput.admission link
  have im := FundFinalInput.inputs link (check.iff.mp ⟨_,ok⟩) (check.frame t ok)
  apply BankFinalStage.wordThen (p := (slots p xs).msg) (i := 8)
  exact BankFinalFinish.quiet im _

variable (h : Finalizer s p xs len e keys) (cfg : Configured s p xs len) (notSample : xs.length ≠ 8)
include h cfg notSample

theorem quiet : Quiet s (Fund.entry p) := by
  intro code t fail
  by_cases sel : Selected xs len (message s p xs len)
  · have size := sel.2.1
    subst len
    rw [FundFinalRoute.route h.serialized.wire sel.1 (BankWire.length ..) sel.2.2
      (BankLayout.instruction h.serialized.wire h.serialized.low).2.1] at fail
    exact selected h cfg sel _ _ fail
  rw [malformed h.serialized notSample sel] at fail
  cases fail
  rfl

theorem receipt : Receipt s p xs len e keys (Fund.entry p s) := by
  cases step : Fund.entry p s with
  | err code scratch =>
    refine ⟨?_,quiet h cfg notSample code scratch step,rfl⟩
    intro request
    obtain ⟨_,ok⟩ := (iff_request h cfg notSample).mpr request
    rw [step] at ok
    contradiction
  | ok result t =>
    cases result
    exact accepted h cfg notSample step

end Program.BankFinalReceipt
