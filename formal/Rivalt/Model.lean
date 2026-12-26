import Init

/-!
Theorems concern committed economic steps. A refused request is a stutter.
Instantiating a step with a real instruction requires a separate implementation argument.
-/
namespace Rivalt

inductive Trace {α : Type} (step : α → α → Prop) : α → α → Prop where
  | start (s : α) : Trace step s s
  | commit {s t u : α} : Trace step s t → step t u → Trace step s u

theorem Trace.preserve {α : Type} {step : α → α → Prop} {s t : α}
    (history : Trace step s t) (P : α → Prop) (initial : P s)
    (next : ∀ a b, P a → step a b → P b) : P t := by
  induction history with
  | start => exact initial
  | commit _ transition ih => exact next _ _ ih transition

/-- A market projects active exposure and claims across current generations only.
T includes signed obligations to and from all parties. S includes reserved market settlement resources. -/
structure Market where
  lots : Int
  claims : Int
  resources : Int
  external : Int
  deriving Repr, DecidableEq

def Market.ok (m : Market) : Prop :=
  m.lots = 0 ∧ 0 ≤ m.resources ∧ m.claims - m.resources + m.external = 0

/-- Custody projection in a common integer unit. Pending fees already in active are
excluded from posted. Separate external insurance remains outside this vault. -/
structure Custody where
  vault : Int
  active : Int
  posted : Int
  earmarked : Int
  deriving Repr, DecidableEq

def Custody.ok (c : Custody) (resources : Int) : Prop :=
  0 ≤ c.active ∧ 0 ≤ c.posted ∧ 0 ≤ c.earmarked ∧
  c.active + c.posted + c.earmarked + resources ≤ c.vault

end Rivalt
