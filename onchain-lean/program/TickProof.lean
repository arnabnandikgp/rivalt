import Tick
import WideProof
import Venue.Release

namespace Program.TickProof
open LeanSVM Venue

/-- The signed tick uses Euclidean division, including inexact negative ticks. -/
def floorTick (magnitude divisor : Nat) (negative : Bool) : Int :=
  let qr := WideProof.scan 1 divisor 128 magnitude
  if negative then -(qr.1 : Int) - (if qr.2 == 0 then 0 else 1) else qr.1

theorem floorExact (magnitude divisor : Nat) (negative : Bool)
    (fits : magnitude < 2^128) (pos : 0 < divisor) :
    floorTick magnitude divisor negative =
      (if negative then -(magnitude : Int) else magnitude) / divisor := by
  unfold floorTick
  rw [WideProof.scanExact 1 divisor pos pos 128 magnitude fits]
  cases negative
  · simp [Int.natCast_ediv]
  · have test : ((divisor : Int) ∣ magnitude) ↔ magnitude % divisor = 0 := by
      rw [Int.dvd_iff_emod_eq_zero, ← Int.natCast_emod]
      omega
    have sign : (divisor : Int).sign = 1 := Int.sign_eq_one_of_pos (by omega)
    simp [Int.neg_ediv, Int.natCast_ediv, test, sign]

theorem representable (tick : Int) :
    (-(2^63) ≤ tick / 64 ∧ tick / 64 < 2^63) ↔ -(2^69) ≤ tick ∧ tick < 2^69 := by
  omega

theorem envelope (c : Venue.Tick.Cell) :
    Venue.Tick.envelope c = true ↔
      c.q.natAbs ≤ 5671372782015 ∧
      c.weight.natAbs ≤ 17014118346046923173168730371588410 - 3*10^21*c.q.natAbs := by
  simp only [Venue.Tick.envelope,decide_eq_true_eq]
  omega

end Program.TickProof
