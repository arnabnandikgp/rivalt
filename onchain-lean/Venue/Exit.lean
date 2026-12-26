import Rivalt

namespace Venue.Exit
open Rivalt Payout

/-- Count only actual settlement steps, never skipped zero claims. -/
inductive Payments (g : Gate) : State → State → Nat → Prop where
  | done (s : State) : Payments g s s 0
  | next {s t u : State} {n : Nat} : Step g s t → Payments g t u n → Payments g s u (n + 1)

/-- A stable, fully reconciled isolated incident can fund every remaining creditor
in at most one payment per slot after any permitted prefix. This is a transfer to
funded cash. Token withdrawal and keeper scheduling are separate obligations. -/
def FundEveryone : Prop :=
  ∀ (g : Gate) (s t : State), g.clear → backed s → Trace (Step g) s t →
    ∃ n ≤ t.slots.length, Payments g t ⟨s.slots.map finish, 0⟩ n

/-- With no inflow, a genuine funding gap precludes complete payment. -/
def NoUnfundedExit : Prop :=
  ∀ (cash : Nat) (slots : List Slot), cash < due slots →
    ¬ ∃ leftover paid : Nat, leftover + paid = cash ∧ due slots ≤ paid

end Venue.Exit
