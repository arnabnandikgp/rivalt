import BankStageCode

namespace Program.BankFinalCodes
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundingWire FundFinalAdmission FundFinalRoute
open BankActivationClock BankActivationResult
variable {s t u v : SvmState} {p q len size code mp ap fp xp old : Ptr}
    {xs ys : List SerializedAccSpec} {e e' : Env} {keys keys' : Nat → Key}
    {m a f x : Raw} {c : RiskWire.Clock} {requested : Nat}
open BankFundRuntime BankFinalForm BankFinalize FundFinalInput BankFundContext

open BankFinalPrefix

def expected (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) :=
  (Early s p xs).or
    (BankCloseCode.expected e.clock (row s p xs 2) (row s p xs 3) (row s p xs 4))

variable (h : Finalizer s p xs 16 e keys) (cfg : Configured s p xs 16)
    (adm : Admitted s p xs e keys)
include h cfg adm

theorem classification : outcome (Fund.entry p s) = expected s p xs e := by
  obtain ⟨t,im,_,epoch,eq⟩ := enter h cfg adm
  unfold step at eq
  rw [BankFundContext.branch im.data,epoch] at eq
  unfold expected Early
  rw [eq]
  cases check : BankFundContext.expected (row s p xs 2) (row s p xs 3) (row s p xs 4)
      (BankFinalizeEpoch.request s p xs) with
  | some => rfl
  | none =>
    obtain ⟨ready,same⟩ := BankFundContext.ready.mp check
    exact BankStageCode.run im ready (epoch.trans same)

theorem refusal : expected s p xs e = some code ↔
    ∃ t, Fund.entry p s = .err code t ∧ traceOf t = traceOf s ∧
      OwnerReceipt.visible s (Fund.entry p s) = s := by
  rw [← classification h cfg adm]
  constructor
  · intro err
    cases step : Fund.entry p s with
    | ok => rw [step] at err;cases err
    | err n t =>
      rw [step] at err
      have same : n = code := Option.some.inj err
      subst n
      have count := adm.1.1
      exact ⟨t,rfl,BankFinalReceipt.quiet h cfg (by omega) code t step,rfl⟩
  · rintro ⟨t,fail,_⟩
    rw [fail];rfl

end Program.BankFinalCodes
