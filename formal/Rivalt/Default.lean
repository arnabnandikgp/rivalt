import Rivalt.Payout
import Rivalt.Risk

namespace Rivalt.Default

/-- Prepared whole-atom debts in canonical market order. A single free
cash balance is passed forward. Each pool receives its own payment. -/
structure Collection where
  cash : Nat
  paid : List Nat
  remaining : List Nat
  deriving Repr, DecidableEq

def collect (cash : Nat) : List Nat → Collection
  | [] => ⟨cash, [], []⟩
  | debt :: rest =>
    let debit := min cash debt
    let tail := collect (cash - debit) rest
    ⟨tail.cash, debit :: tail.paid, (debt - debit) :: tail.remaining⟩

theorem singleBudget (cash : Nat) (debts : List Nat) :
    let result := collect cash debts
    result.cash + result.paid.sum = cash ∧
    result.remaining.sum + result.paid.sum = debts.sum ∧
    result.remaining.sum = debts.sum - cash ∧ result.cash = cash - debts.sum := by
  induction debts generalizing cash with
  | nil => simp [collect]
  | cons d ds ih =>
    have h := ih (cash - min cash d)
    simp only [collect, List.sum_cons] at *
    omega

theorem exactNeed (cash added : Nat) (debts : List Nat) :
    (collect (cash + added) debts).remaining.sum = 0 ↔ debts.sum - cash ≤ added := by
  rw [(singleBudget _ _).2.2.1]
  omega

/-- Empty resources cannot establish an isolated incident. -/
def evidence (cash : Nat) (claim : Int) : Option Nat :=
  if (cash : Int) + claim < 0 then some (-(cash + claim)).toNat else none

theorem deficit (cash amount : Nat) (claim : Int) :
    evidence cash claim = some amount ↔ 0 < amount ∧ (cash : Int) + claim = -(amount : Int) := by
  unfold evidence
  split <;> simp <;> omega

/-- A verified cross session may drop just its own hold, once per market.
The aggregate includes other sessions. Isolated restrictions are separate. -/
structure Holds where
  own : Nat → Bool
  others : Nat → Nat
  isolated : Nat → Bool

def blocked (h : Holds) (m : Nat) : Prop :=
  h.own m = true ∨ 0 < h.others m ∨ h.isolated m = true

def release (h : Holds) (market remaining : Nat) : Holds :=
  { h with own := fun m => if market = m ∧ remaining = 0 then false else h.own m }

theorem scope (h : Holds) (market remaining : Nat) :
    (∀ m, m ≠ market → (blocked (release h market remaining) m ↔ blocked h m)) ∧
    (blocked (release h market remaining) market ↔
      (remaining ≠ 0 ∧ h.own market = true) ∨
      0 < h.others market ∨ h.isolated market = true) ∧
    (release (release h market remaining) market remaining).own =
      (release h market remaining).own := by
  constructor
  · intro m hm
    simp [blocked, release, Ne.symm hm]
  constructor
  · by_cases r : remaining = 0 <;> simp [blocked, release, r]
  · funext m
    simp [release]

/-- Eligible full isolated pair. The distressed leg receives the signed
notional qP - equity on close, the opposite receives its exact negative.
Other marks and accruals are included in each signed net claim. -/
def close (claim q price signedGross : Int) := claim - q * price + signedGross

theorem pair (q price cash source opposite openProfit : Int)
    (distressed : cash + source < 0) (profitable : -(cash + source) ≤ openProfit)
    (net : -(cash + source) ≤ opposite) :
    let equity := cash + source
    let gross := q * price - equity
    let a := close source q price gross
    let b := close opposite (-q) price (-gross)
    a = -cash ∧ 0 ≤ b ∧ opposite - b = -equity ∧
    0 < opposite - b ∧ opposite - b ≤ openProfit ∧
    a + b = source + opposite ∧ b - (source + opposite) = cash := by
  simp only [close, Int.neg_mul]
  omega

/-- When the shortfall is funded exactly, an already verified clear incident
can pay every creditor. The incoming source is explicitly external. -/
theorem recapitalize (slots : List Payout.Slot) (cash : Nat)
    (short : cash ≤ Payout.due slots) (g : Payout.Gate) (ok : g.clear) :
    let gap := Payout.due slots - cash
    let start : Payout.State := ⟨slots, cash + gap⟩
    Trace (Payout.Step g) start ⟨slots.map Payout.finish, 0⟩ := by
  exact Payout.canFinish ok (s := ⟨slots, cash + (Payout.due slots - cash)⟩)
    (by simp only [Payout.backed]; omega)

/-- Without another funding source, full payment is impossible even if
the exact-coverage guard were relaxed but cash conservation retained. -/
theorem shortfall (cash incoming required : Nat) (short : cash + incoming < required) :
    ¬ ∃ leftover paid : Nat, leftover + paid = cash + incoming ∧ required ≤ paid := by
  omega

theorem vqCross (extra : Nat) :
    (collect (24 + extra) [70, 70]).remaining.sum = 0 ↔ 116 ≤ extra := by
  rw [exactNeed]
  rfl

example : collect 24 [70, 70] = ⟨0, [24, 0], [46, 70]⟩ := by rfl
example : collect 139 [70, 70] = ⟨0, [70, 69], [0, 1]⟩ := by rfl
example : collect 140 [70, 70] = ⟨0, [70, 70], [0, 0]⟩ := by rfl

/-- Reservation release in internal units. Held backing has already crossed
custody. Only complete atoms of the unused balance can cross back. -/
theorem refund (held face prior scale : Nat) (s : 0 < scale) (valid : face ≤ held)
    (dust : prior < scale) :
    let unused := prior + held - face
    let atoms := unused / scale
    let carry := unused % scale
    face + scale * atoms + carry = prior + held ∧ carry < scale ∧
    (face = held → atoms = 0 ∧ carry = prior) := by
  have h := Nat.div_add_mod (prior + held - face) scale
  have r := Nat.mod_lt (prior + held - face) s
  refine ⟨by omega, r, ?_⟩
  intro same
  simp [same, Nat.div_eq_of_lt dust, Nat.mod_eq_of_lt dust]

theorem drawable (funded limit used draw : Nat) (valid : used ≤ limit) :
    draw ≤ min funded (limit - used) ↔ draw ≤ funded ∧ used + draw ≤ limit := by
  omega

/-- Bound both sides of a cohort receipt from normalized q, w. No rounded
per-member entry price is needed. Works on either side of the book. -/
theorem receipt (q w lower upper y : Int)
    (lo : min (q*lower) (q*upper) ≤ w) (hi : w ≤ max (q*lower) (q*upper)) :
    let a := q * (y - lower)
    let b := q * (y - upper)
    let equity := q * y - w
    max equity 0 ≤ max (max a b) 0 ∧ max (-equity) 0 ≤ -min (min a b) 0 := by
  simp only [Int.mul_sub]
  omega

end Rivalt.Default
