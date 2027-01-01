import FirmComplete

namespace Program.FirmSurface
open Venue Wire
/-! The structural checks shared by enroll_binding and publish_binding.
A segment includes its first lot and excludes its end. Marginal
prices are whole atoms. A ladder has zero slope on every segment. -/
structure Segment where
  stop : Nat
  offset : Nat
  slope : Nat

def spread (r : Segment) (first lot : Nat) := r.offset + r.slope * (lot-first)

def last (r : Segment) (first : Nat) := spread r first (r.stop-1)

def accept (ladder : Bool) (first previous : Nat) (r : Segment) :=
  first < r.stop && r.stop ≤ 100000000 && previous ≤ r.offset &&
    r.offset < 2^32 && r.slope < 2^32 && (!ladder || r.slope == 0)

def scan (ladder : Bool) (first previous : Nat) : List Segment → Option Nat
  | [] => some previous
  | r :: rs => if accept ladder first previous r then
      scan ladder r.stop (last r first) rs else none

/-- Enforce a bound on every occupied lot independently of the cached endpoint. -/
def Within (cap first : Nat) : List Segment → Prop
  | [] => True
  | r :: rs => (∀ lot, first ≤ lot → lot < r.stop → spread r first lot ≤ cap) ∧
    Within cap r.stop rs

variable {r : Segment} {ladder : Bool} {first previous cap edge : Nat} {rs : List Segment}

theorem limits (ok : accept ladder first previous r) :
    first < r.stop ∧ r.stop ≤ 100000000 ∧ previous ≤ r.offset ∧
    r.offset < 2^32 ∧ r.slope < 2^32 ∧ (ladder = true → r.slope = 0) := by
  cases ladder <;> simpa [accept,and_assoc] using ok

theorem terminal (ok : accept ladder first previous r) :
    previous ≤ last r first ∧ last r first + 1 < 2^64 := by
  obtain ⟨low,high,prev,off,slope,_⟩ := limits ok
  have prod := Nat.mul_le_mul (Nat.le_of_lt slope)
    (show r.stop-1-first ≤ 100000000 by omega)
  unfold last spread
  omega

theorem maximum (ok : accept ladder first previous r) :
    (∀ lot, first ≤ lot → lot < r.stop → spread r first lot ≤ cap) ↔ last r first ≤ cap := by
  have start := (limits ok).1
  constructor
  · intro all
    exact all (r.stop-1) (by omega) (by omega)
  · intro limit lot _ lt
    exact Nat.le_trans (Nat.add_le_add_left (Nat.mul_le_mul_left r.slope
      (show lot-first ≤ r.stop-1-first by omega)) r.offset) limit

theorem exactBound (pass : scan ladder first previous rs = some edge) (cap : Nat) :
    edge ≤ cap ↔ previous ≤ cap ∧ Within cap first rs := by
  induction rs generalizing first previous with
  | nil =>
    simp only [scan,Option.some.injEq] at pass
    simp [Within,pass]
  | cons r rs ih =>
    rw [scan] at pass
    split at pass
    · rename_i ok
      rw [ih pass,Within,maximum ok]
      exact ⟨fun h => ⟨Nat.le_trans (terminal ok).1 h.1,h⟩,fun h => h.2⟩
    contradiction

theorem finite (pass : scan ladder first previous rs = some edge)
    (start : previous + 1 < 2^64) : edge + 1 < 2^64 := by
  induction rs generalizing first previous with
  | nil => simp only [scan,Option.some.injEq] at pass; exact pass ▸ start
  | cons r rs ih =>
    rw [scan] at pass
    split at pass
    · rename_i ok
      exact ih pass (terminal ok).2
    contradiction

end Program.FirmSurface
