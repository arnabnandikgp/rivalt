import BankReportIdentity

namespace Program.BankReportRole
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open FundReporter GovernInput OwnerScratch GovernCheck BankActivationClock
variable {r d b pid clk : Ptr} {e : Env} {rep dom auth : Raw}
    (h : View s r d mp b pid clk e rep dom m auth) (valid : Governance.role e dom auth = true)

def entitled (c : RiskWire.Clock) (m auth : Raw) : Prop :=
  field auth 74 4 = field m 42 4 ∧ byte auth 78 = 1 ∧ byte auth 87 = 1 ∧ c.time < int auth 79 8

def expected (c : RiskWire.Clock) (rep m auth : Raw) : Option Ptr :=
  letI : Decidable (entitled c m auth) := by unfold entitled;infer_instance
  (BankReportIdentity.identity rep auth).or (if entitled c m auth then none else some 6001)

include h valid in
theorem checked : outcome (Fund.reporter r d mp b pid clk s) = expected e.clock rep m auth := by
  letI : Decidable (entitled e.clock m auth) := by unfold entitled;infer_instance
  rw [FundReporter.parts]
  unfold expected
  have first : outcome (inspect r d b pid s) = BankReportIdentity.identity rep auth := by
    rw [BankReportIdentity.check h valid]
    cases BankReportIdentity.identity rep auth <;> rfl
  apply BankFundOutcome.carry first
  intro u initial
  have eq := ((FundReporter.inspected h u).mp initial).2
  subst u
  have adr := GovernLookup.role (domainRaw := dom) h.info h.room h.lookup
  obtain ⟨t,step⟩ := adr.iff.mpr (BankReportIdentity.record valid).2.2
  apply BankGateCode.read step
  have spec := FundReporter.permitted h (adr.frame t step) t
  have result := BankReportGate.single (P := entitled e.clock m auth) (code := 6001) spec (by
    simp only [permission,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,loadU32,rawLoadU32,loadU8,rawLoadU8]
    exact ⟨_,rfl⟩)
  rw [result]
  split <;> rfl

end Program.BankReportRole
