import Rivalt.Payout

namespace Rivalt.Pilot

def cap : Nat := 1000000000000000
def max64 : Nat := 18446744073709551615

def validMove (s d n : Nat) : Prop :=
  s ≤ cap ∧ 0 < n ∧ n ≤ s ∧ d + n ≤ cap

/-- Mathematical reading of the guard, checked_sub, checked_add and cap filter. -/
def move (s d n : Nat) : Option (Nat × Nat) :=
  if s > cap ∨ d > cap ∨ n = 0 then none
  else if s < n then none
  else if d + n > max64 then none
  else if d + n ≤ cap then some (s - n, d + n) else none

theorem moveSpec (s d n left right : Nat) :
    move s d n = some (left, right) ↔
      validMove s d n ∧ left + n = s ∧ right = d + n := by
  unfold move validMove cap max64
  simp <;> omega

/-- Flat trading-only, whole atoms, valid nonnegative position and price.
Unit conversion back into the signed journal happens at the IO boundary. -/
def fund (owed cash pool request minimum : Nat) (restricted : Bool) : Option Nat :=
  if cash > cap ∨ pool > cap ∨ request > cap ∨ minimum > request ∨ restricted then none
  else
    let paid := min (min owed request) pool
    if paid < minimum ∨ cash + paid > cap then none else some paid

theorem fundSpec (owed cash pool request minimum n : Nat) (restricted : Bool) :
    fund owed cash pool request minimum restricted = some n ↔
    restricted = false ∧ pool ≤ cap ∧ request ≤ cap ∧
    n = min (min owed pool) request ∧ minimum ≤ n ∧ cash + n ≤ cap := by
  cases restricted <;> simp [fund] <;> omega

/-- The extra positivity check is in checked_payment, outside the primitive.
The other slots determine the pool even though this is a single-slot update. -/
theorem realizesPayment (g : Payout.Gate) (hg : g.clear) (p : Payout.Slot)
    (rest : List Payout.Slot) (pool request minimum n : Nat)
    (hs : pool = Payout.due (p :: rest))
    (h : fund p.owed p.cash pool request minimum false = some n) (pos : 0 < n) :
    Payout.Step g ⟨p :: rest, pool⟩
      ⟨⟨p.owed - n, p.cash + n⟩ :: rest, pool - n⟩ ∧
    move pool p.cash n = some (pool - n, p.cash + n) := by
  obtain ⟨_, hp, _, eq, _, hc⟩ := (fundSpec ..).mp h
  constructor
  · exact .pay hg hs (.first _ _ n pos (by omega))
  · apply (moveSpec ..).mpr
    unfold validMove
    omega

end Rivalt.Pilot
