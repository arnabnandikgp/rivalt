import LaneCashDebt

namespace Program.LaneCashHealth
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndCredit (unit limit)
open Portfolio (Row due settled valid)
open Rivalt.Risk (claim)

structure Policy where
  baseLimit : Nat
  reservedBase : Nat
  reservedCash : Nat
  stressBps : Nat

def gross (x : Row) := x.leg.q.natAbs * x.price.toNat
def rounded (g rate : Nat) := (g * rate + (10000 * unit - 1)) / (10000 * unit)
def normal (x : Row) := rounded (gross x) x.initial.toNat
def stress (x : Row) (p : Policy) := rounded (gross x) p.stressBps
def unpaid (x : Row) := (-(claim (settled x) x.price x.index)).toNat

def funded (c f : Nat) := f < unit && c * unit + f ≤ limit * unit

def admits (x : Row) (p : Policy) (c f : Nat) :=
  funded c f && p.stressBps ≤ 10000 && stress x p ≤ limit && p.reservedCash ≤ c &&
    (normal x + stress x p + p.reservedCash) * unit + unpaid x ≤ c * unit + f

theorem roundBound (g rate n : Nat) :
    rounded g rate ≤ n ↔ g * rate ≤ n * (10000 * unit) := by
  unfold rounded unit
  omega

theorem minimal (g rate : Nat) :
    g * rate ≤ rounded g rate * (10000 * unit) ∧
      (0 < rounded g rate → (rounded g rate - 1) * (10000 * unit) < g * rate) := by
  refine ⟨(roundBound g rate _).mp (Nat.le_refl _),fun h => ?_⟩
  exact Nat.lt_of_not_ge (fun he => by have := (roundBound g rate _).mpr he; omega)

theorem funded_iff (c f : Nat) :
    funded c f ↔ c ≤ limit ∧ f < unit ∧ (c = limit → f = 0) := by
  simp only [funded,Bool.and_eq_true,decide_eq_true_eq,unit,limit]
  omega

/-- Only a negative marked claim reduces eligible capital. Each rounded
component is charged separately before testing the exact subatom loss. -/
theorem eligibility (x : Row) (p : Policy) (c f : Nat) :
    admits x p c f ↔ funded c f ∧ p.stressBps ≤ 10000 ∧ stress x p ≤ limit ∧
      p.reservedCash ≤ c ∧
      ((normal x + stress x p : Nat) : Int) * Portfolio.unit ≤
        (c : Int) * Portfolio.unit + f - (p.reservedCash : Int) * Portfolio.unit +
          min 0 (claim (settled x) x.price x.index) := by
  simp only [admits,Bool.and_eq_true,decide_eq_true_eq,unpaid,unit,Portfolio.unit,
    and_assoc]
  refine and_congr_right fun _ => and_congr_right fun _ => and_congr_right fun _ =>
    and_congr_right fun _ => ?_
  constructor
  · intro ok
    have := of_decide_eq_true ok
    omega
  · intro ok
    apply decide_eq_true
    omega

theorem reservations {x : Row} {p : Policy} {c f : Nat} (ok : admits x p c f) :
    p.reservedCash + normal x + stress x p ≤ c := by
  have hf := (funded_iff c f).mp (eligibility x p c f |>.mp ok).1
  simp only [admits,Bool.and_eq_true,decide_eq_true_eq,unit] at ok
  unfold unit at hf
  omega

theorem bounded (x : Row) (p : Policy) (hx : valid x) (hp : p.stressBps ≤ 10000) :
    gross x ≤ 10^29 ∧ gross x * x.initial.toNat ≤ 10^33 ∧
    gross x * p.stressBps ≤ 10^33 := by
  simp only [Portfolio.valid,Portfolio.validLeg,Portfolio.within,Portfolio.priceLimit,
    Bool.and_eq_true,decide_eq_true_eq] at hx
  have q : x.leg.q.natAbs ≤ 100000000 := by omega
  have price : x.price.toNat ≤ 10^21 := by omega
  have g : gross x ≤ 10^29 := by exact (Nat.mul_le_mul q price : _ ≤ 100000000 * 10^21)
  have i : x.initial.toNat ≤ 10000 := by omega
  have a := Nat.mul_le_mul g i
  have b := Nat.mul_le_mul g hp
  exact ⟨g,a,b⟩

end Program.LaneCashHealth
