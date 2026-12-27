import Rivalt

namespace Venue.Never
open Rivalt Routing

/-- Successful selection in the modeled route list respects signed membership,
current epochs, volume, the aggregate fee ceiling and the all-in bound.
The caller must still authenticate the inputs and enforce the gross limit. -/
def SignedFill : Prop :=
  ∀ (o : Order) (routes : List Route) (pages : List Nat) (w : Route),
    Execution.bounded o routes pages = .ok (some w) →
    o.signed.length ≤ 3 ∧ w.legs.length ≤ 2 ∧ lots w = o.quantity ∧
    (∀ l ∈ w.legs, l.current ∈ o.signed ∧ l.live = true) ∧
    fee (gross w) ≤ o.maxFee ∧
    (if o.buy then net o w ≤ o.limit else o.limit ≤ net o w) ∧
    (∀ p ∈ w.pages, p ∈ pages)

/-- A missing page for a better route cannot license a worse fill. -/
def NoDowngrade : Prop :=
  ∀ (o : Order) (routes : List Route) (pages : List Nat) (w : Route) (p : Nat),
    best o routes = some w → p ∈ w.pages → p ∉ pages →
    ¬ ∃ r, Execution.bounded o routes pages = .ok (some r)

/-- Releasing this session's hold cannot clear another session or another market. -/
def ScopedHolds : Prop :=
  ∀ (h : Default.Holds) (m remaining : Nat),
    (∀ j, j ≠ m → (Default.blocked (Default.release h m remaining) j ↔ Default.blocked h j)) ∧
    (Default.blocked (Default.release h m remaining) m ↔
      (remaining ≠ 0 ∧ h.own m = true) ∨ 0 < h.others m ∨ h.isolated m = true)

/-- A shortage by itself cannot justify an incident or a preferential payment.
The second conjunct concerns the private isolated pause exception only. -/
def NoShortcut : Prop :=
  (∀ (cash : Nat) (claim : Int), 0 ≤ (cash : Int) + claim → Default.evidence cash claim = none) ∧
  (∀ (s : Payout.State) (g : Payout.Gate), s.pool < Payout.due s.slots →
    ¬ ∃ t, Payout.Step g s t)

end Venue.Never
