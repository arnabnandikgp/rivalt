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

/-- Across any number of verified market debts the same cash is spent only once.
The outstanding amount is determined without assuming recapitalization. -/
def OneBudget : Prop :=
  ∀ (cash : Nat) (debts : List Nat),
    let result := Default.collect cash debts
    result.cash + result.paid.sum = cash ∧
    result.remaining.sum + result.paid.sum = debts.sum ∧
    result.remaining.sum = debts.sum - cash

end Venue.Headline
