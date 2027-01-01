import LaneEndCredit
import Venue.Release

namespace Program.LaneCashDebt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndCredit (unit limit)
open Portfolio (Row due settled Collection)

/-- A maker can spend the fractional balance against only the tail of
its own realized loss. A whole debit cannot use a fractional balance. -/
def used (debt fraction : Nat) := min (debt % unit) fraction
def charge (debt fraction : Nat) := (debt - used debt fraction + (unit-1)) / unit
def dust (debt fraction : Nat) := charge debt fraction * unit + used debt fraction - debt

def row (x : Row) (f : Nat) : Collection :=
  ⟨x.market, settled x, charge (due x).toNat f, due x, dust (due x).toNat f⟩

theorem limits (d f : Nat) : used d f ≤ d ∧ used d f ≤ f ∧ used d f < unit := by
  have lt := Nat.mod_lt d (show 0 < unit by decide)
  have le := Nat.mod_le d unit
  unfold used
  omega

theorem chargeCases (d f : Nat) :
    charge d f = d / unit + (if f < d % unit then 1 else 0) := by
  unfold charge used unit
  split <;> omega

theorem allocation (d f : Nat) :
    charge d f * unit + used d f = d + dust d f ∧ dust d f < unit ∧
    (dust d f = 0 ↔ d % unit ≤ f) := by
  have lim := (limits d f).1
  unfold dust
  rw [chargeCases]
  unfold used unit at *
  split <;> omega

theorem noRounding (d f : Nat) (h : d % unit = 0) :
    used d f = 0 ∧ charge d f = d / unit ∧ dust d f = 0 := by
  simp [used,chargeCases,h,(allocation d f).2.2.mpr (by omega)]

theorem covered (d f : Nat) :
    charge d f = 0 ↔ d < unit ∧ d ≤ f := by
  rw [chargeCases]
  unfold unit
  split <;> omega

theorem effects (x : Row) (f : Nat) :
    let y := row x f
    y.position.q = x.leg.q ∧ y.position.basis = x.leg.basis ∧
    y.position.checkpoint = x.leg.q * x.index ∧
    0 ≤ y.position.trading ∧ 0 ≤ y.position.funding ∧
    Rivalt.Risk.claim y.position x.price x.index =
      Rivalt.Risk.claim x.leg x.price x.index + y.pool ∧
    y.pool ≥ 0 ∧ y.atoms * Portfolio.unit + used y.pool.toNat f = y.pool + y.dust ∧
    0 ≤ y.dust ∧ y.dust < Portfolio.unit := by
  have h := Portfolio.settlement x
  have k := allocation (due x).toNat f
  simp only [row,Portfolio.unit]
  unfold unit at k
  simp only at h
  exact ⟨rfl,rfl,rfl,h.2.2.2.1,h.2.2.2.2.1,h.2.2.2.2.2.2,h.2.2.2.2.2.1,
    by omega, by omega, by omega⟩

end Program.LaneCashDebt
