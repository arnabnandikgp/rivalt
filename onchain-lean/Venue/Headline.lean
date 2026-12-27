import Rivalt

/-! Public financial promises at the level of ledger projections. The venue still owes
the decoding, disjointness and per-instruction refinement arguments. -/
namespace Venue.Headline
open Rivalt

/-- Each committed prefix balances exposure and claims and preserves exact custody
slack. The journal derives X from operations. A refusal leaves the projection alone. -/
def Conservation : Prop :=
  ∀ a b : Book, a.ok → Trace Commit a b →
    b.market.lots = 0 ∧ b.market.claims - b.market.resources + b.market.external = 0 ∧
    0 ≤ b.market.resources ∧ b.funds.ok b.market.resources ∧ b.surplus = a.surplus

/-- A withdrawal cannot draw on reservations or unpaid gains.
Inputs share a unit. The caller must supply all claims and the actual initial margin. -/
def FundedWithdrawal : Prop :=
  ∀ (claims : List Int) (cash reserved initial amount : Int),
    0 ≤ reserved → 0 ≤ initial → initial + amount ≤ cash - reserved + Risk.losses claims →
    amount ≤ cash - reserved ∧ initial ≤ cash - amount + claims.sum

/-- The caller supplies whole-atom debts in market order. Each slot receives the
lesser of its debt and the budget left after all earlier slots. -/
def OneBudget : Prop :=
  ∀ (cash : Nat) (debts : List Nat),
    let result := Default.collect cash debts
    result.cash + result.paid.sum = cash ∧
    result.remaining.sum + result.paid.sum = debts.sum ∧
    result.remaining.sum = debts.sum - cash ∧
    result.paid.length = debts.length ∧ result.remaining.length = debts.length ∧
    ∀ (before after : List Nat) (debt : Nat), debts = before ++ debt :: after →
      let payment := min (cash - before.sum) debt
      result.paid[before.length]? = some payment ∧
      result.remaining[before.length]? = some (debt - payment)

end Venue.Headline
