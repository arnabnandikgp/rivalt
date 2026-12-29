import BankSampleAuth

namespace Program.BankSampleCodes
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankWire BankTable BankAuthority FundSampleAdmission FundSampleRoute
open GovernInput GovernLookup BankObserved BankOriginal OwnerScratch GovernCheck
open BankSampleForm BankSampleRuntime BankSampleLink FundSampleClock
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key}

/- Account and role-record validity do not imply reporter permission. -/
def Admitted (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) (keys : Nat → Key) :=
  let y := inputRows s p xs
  xs.length = 8 ∧ Selected 168 (message s p xs 168) ∧ BankAlias.Distinct keys xs.length ∧
    Allowed e y ∧ Governance.role e y.d y.b = true

def expected (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) :=
  BankSampleAuth.expected e (inputRows s p xs) (message s p xs 168)

variable (h : Sampler s p xs 168 e keys) (cfg : Configured s p xs 168)
    (adm : Admitted s p xs e keys)
include h cfg adm

theorem classification : outcome (Fund.entry p s) = expected s p xs e := by
  obtain ⟨n,sel,dist,allow,role⟩ := adm
  have body := BankSampleBody.allowed h.id ((BankAlias.distinct h.canonical).mpr dist) n allow role
  exact BankSampleAuth.run (BankSampleLink.linked h n sel body (cfg n sel body)) allow role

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
      exact ⟨t,rfl,BankSampleReceipt.quiet h.serialized adm.1 code t step,rfl⟩
  · rintro ⟨t,fail,_⟩
    rw [fail];rfl

end Program.BankSampleCodes
