import BankFinalCodes

namespace Program.BankReportGate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankActivationClock

/- Resolve the last guard of a read-only check by reusing its independent
success predicate. The state and code on failure follow from the guard. -/
theorem single {P : Prop} [Decidable P] {op : SolanaM Unit}
    (tested : op s = .ok () s ↔ P ∧ s = s)
    (last : ∃ b, op s = SolanaM.require b code s) :
    op s = response s (if P then none else some code) := by
  by_cases yes : P
  · rw [ite_eq_left yes];exact tested.mpr ⟨yes,rfl⟩
  obtain ⟨b,eq⟩ := last
  have no : b = false := Bool.eq_false_iff.mpr fun pass =>
    yes (tested.mp (eq.trans ((require_ok_iff ..).mpr ⟨pass,rfl⟩))).1
  rw [ite_eq_right yes,eq,no];rfl

theorem combine {op : SolanaM Unit} {next : Unit → SolanaM Unit}
    {a b : Option Ptr} (first : op s = response s a)
    (tail : a = none → next () s = response s b) :
    (op >>= next) s = response s (a.or b) := by
  simp only [Bind.bind,SolanaM.bind,first]
  cases a with
  | some => rfl
  | none => exact tail rfl

end Program.BankReportGate
