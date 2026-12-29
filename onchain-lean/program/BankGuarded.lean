import BankReportCode

namespace Program.BankGuarded
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

/- Some arithmetic operations have internal checks with other codes.
Constrain failures only at the actual state reached after prior guards. -/
def AtState (s : SvmState) (op : SolanaM Unit) (code : Ptr) :=
  ∀ err t, op s = .err err t → err = code

variable {op : SolanaM Unit} {next : Unit → SolanaM Unit}

theorem afterRead {α : Type} {load : SolanaM α} {x : α} {k : α → SolanaM Unit}
    (ok : load s = .ok x t) (last : AtState t (k x) code) : AtState s (load >>= k) code := by
  simpa only [AtState,Bind.bind,SolanaM.bind,ok] using last

theorem afterWord {p i : Ptr} {k : Ptr → SolanaM Unit}
    (last : AtState s (k (s.readU64 (p+i))) code) : AtState s (loadU64 p i >>= k) code :=
  afterRead rfl last

theorem afterGuard {P : Prop} {F : SvmState → Prop}
    (spec : FundSpec.Spec s op P F) (first : Only code op)
    (rest : ∀ t, P → F t → AtState t (next ()) code) : AtState s (op >>= next) code := by
  intro err t bad
  simp only [Bind.bind,SolanaM.bind] at bad
  cases step : op s with
  | ok arg u =>
    cases arg
    rw [step] at bad
    exact rest _ (spec.committed step).1 (spec.committed step).2 _ _ bad
  | err n u =>
    rw [step] at bad
    cases bad
    exact first _ _ _ step

theorem success (ok : op s = .ok () t) : AtState s op code := by
  intro err t bad
  rw [ok] at bad
  contradiction

end Program.BankGuarded
