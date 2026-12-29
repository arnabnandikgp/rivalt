import BankFinalRepeat

namespace Program.BankFundOutcome
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}

/- Helpers for classifying the first refusal without prescribing
the scratch state of a failed operation. -/
def Only {α : Type} (fault : Ptr) (op : SolanaM α) :=
  ∀ s c t, op s = .err c t → c = fault

theorem bind {α β : Type} {op : SolanaM α} {next : α → SolanaM β}
    (first : Only code op) (last : ∀ x, Only code (next x)) : Only code (op >>= next) := by
  intro s c t fail
  simp only [Bind.bind,SolanaM.bind] at fail
  cases step : op s with
  | ok x u =>
    rw [step] at fail
    exact last x u c t fail
  | err n u =>
    rw [step] at fail
    cases fail
    exact first _ _ _ step

theorem gate (b : Bool) (code : Ptr) : Only code (SolanaM.require b code) := by
  intro s c t fail
  cases b <;> simp [SolanaM.require,SolanaM.pure,SolanaM.fail] at fail
  exact fail.1.symm

theorem classified {op : SolanaM Unit} {P : Prop} [Decidable P] {F : SvmState → Prop}
    (spec : FundSpec.Spec s op P F) (only : Only code op) :
    outcome (op s) = if P then none else some code := by
  cases step : op s with
  | ok x t =>
    cases x
    rw [ite_eq_left (spec.committed step).1];rfl
  | err n t =>
    have no : ¬ P := by
      intro yes
      obtain ⟨_,pass⟩ := spec.complete yes
      rw [step] at pass
      contradiction
    rw [ite_eq_right no,only _ _ _ step]
    rfl

theorem carry {codeResult : Option Ptr} {op : SolanaM Unit} {next : Unit → SolanaM Unit} {result : Option Ptr}
    (first : outcome (op s) = result)
    (tail : ∀ u, op s = .ok () u → outcome (next () u) = codeResult) :
    outcome ((op >>= next) s) = (result.or codeResult) := by
  simp only [Bind.bind,SolanaM.bind]
  cases step : op s with
  | err n t =>
    rw [step] at first
    rw [← first]
    rfl
  | ok x t =>
    cases x
    rw [step] at first
    rw [← first]
    exact tail _ step

end Program.BankFundOutcome
