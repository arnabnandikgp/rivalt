import LaneCashPayment

namespace Program.LaneCashBound
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndCredit (unit limit)
open LaneCashHealth (normal stress unpaid funded Policy)
open LaneCashDebt (charge used)
open LaneCashMove (Funds post)
open Portfolio (Row due)
open WideMemory (value Fits Apart Stored)
variable {s t u : SvmState} {ctx ip n : Ptr} {x : Row} {p : Policy} {m : Funds}

/-- The executable stores gross times the rate in price ticks. Each
denominator absorbs the price quantum before the two independent ceilings. -/
def margin (v : Nat) := CollectCeiling.charge v 10000000000

theorem scale (v g r : Nat) (eq : v * 1000000 = g * r) :
    margin v = LaneCashHealth.rounded g r := by
  unfold margin CollectCeiling.charge LaneCashHealth.rounded unit
  rw [← eq]
  split <;> omega

structure Totals (s : SvmState) (ctx ip : Ptr) (m : Funds) (x : Row) (p : Policy) : Prop where
  cash : (s.readU64 (ip+45)).toNat = m.cash
  held : (s.readU64 (ip+137)).toNat = p.reservedCash
  cost : (s.readU64 (ctx+144)).toNat = charge (due x).toNat m.fraction
  rest : (s.readU64 (ctx+464)).toNat + used (due x).toNat m.fraction = m.fraction
  ordinary : value s (ctx+96) * 1000000 = LaneCashHealth.gross x * x.initial.toNat
  stress : value s (ctx+80) * 1000000 = LaneCashHealth.gross x * p.stressBps
  loss : value s (ctx+112) = unpaid x

theorem snapshot (h : Totals s ctx ip m x p) :
    Collect.ceiling (ctx+96) 10000000000 s = CollectCeiling.answer s (normal x) ∧
    Collect.ceiling (ctx+80) 10000000000 s = CollectCeiling.answer s (stress x p) := by
  rw [CollectCeiling.read _ _ _ (by decide) (by decide),
    CollectCeiling.read _ _ _ (by decide) (by decide)]
  unfold normal stress
  rw [← scale _ _ _ h.ordinary,← scale _ _ _ h.stress]
  exact ⟨rfl,rfl⟩

def Enough (cash held amount debit extra initial buffer loss : Nat) :=
  debit + amount + held + initial + buffer ≤ cash ∧
    loss ≤ (cash - debit - amount - held - initial - buffer) * unit + extra

theorem capacity (cash held amount debit extra initial buffer loss : Nat) (small : extra < unit) :
    Enough cash held amount debit extra initial buffer loss ↔
    (debit + amount + held + initial + buffer) * unit + loss ≤ cash * unit + extra := by
  unfold Enough unit
  unfold unit at small
  omega

theorem ready (cap : funded m.cash m.fraction) (rate : p.stressBps ≤ 10000)
    (a : Nat) :
    let d := charge (due x).toNat m.fraction
    let y := post m (due x).toNat a
    Enough m.cash p.reservedCash a d y.fraction (normal x) (stress x p) (unpaid x) ↔
      d + a ≤ m.cash ∧ LaneCashHealth.admits x p y.cash y.fraction = true := by
  have range := (LaneCashHealth.funded_iff _ _).mp cap
  have left : (post m (due x).toNat a).fraction < unit :=
    Nat.lt_of_le_of_lt (Nat.sub_le _ _) range.2.1
  simp only [capacity _ _ _ _ _ _ _ _ left, LaneCashHealth.admits,funded,Bool.and_eq_true,
    decide_eq_true_eq]
  simp only [post,unit,limit] at left range ⊢
  omega

end Program.LaneCashBound
