import MakerQuoteLot

namespace Program.MakerQuoteTotal
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRule (Order base capacity priced cost marginal)
open MakerQuoteLot (adjustment count)
open MakerShape (Ladder depth)
variable {x : Bytes} {o : Order} {j n : Nat}

/-- A per-lot price using the active region and signed inventory change.
This definition does not use a prefix integral or a difference of costs. -/
def lot (x : Bytes) (o : Order) (j : Nat) : Int :=
  if o.side = 0 then (o.anchor : Int) + adjustment x o j else (o.anchor : Int) - adjustment x o j

def gross (x : Bytes) (o : Order) (n : Nat) :=
  ((List.range n).map (lot x o)).sum

theorem sum_step (x : Bytes) (o : Order) (n : Nat) :
    gross x o (n+1) = gross x o n + lot x o n := by
  simp [gross,List.range_succ,List.sum_append]

theorem exact (step : 0 < Wire.read x 201 8) (o : Order) (n : Nat) :
    cost x o n = gross x o n := by
  induction n with
  | zero => simp [gross,cost,MakerQuoteRule.inventory]
  | succ n ih =>
    rw [sum_step,← ih]
    have inc : marginal x o n = lot x o n := MakerQuoteLot.price step o n
    unfold marginal at inc
    omega

theorem inside (lad : Ladder x (base o) (count x o))
    (within : o.consumed+o.lots ≤ depth x (base o) (count x o))
    (first : priced (lot x o 0) = true)
    (last : priced (lot x o (o.lots-1)) = true) (lt : j < o.lots) :
    1 ≤ lot x o j ∧ lot x o j ≤ 1000000 := by
  have a := MakerQuoteLot.monotone lad (Nat.zero_le j) (by omega)
  have b := MakerQuoteLot.monotone lad (show j ≤ o.lots-1 by omega) (by omega)
  by_cases h : o.side = 0 <;> simp [priced,lot,h] at first last ⊢ <;> omega

theorem priced_lots (good : MakerQuoteRule.valid x o = true) :
    0 < Wire.read x 201 8 ∧ ∀ j, j < o.lots → 1 ≤ lot x o j ∧ lot x o j ≤ 1000000 := by
  simp only [MakerQuoteRule.valid,Bool.and_eq_true,decide_eq_true_eq,MakerShapeCheck.valid] at good
  obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨shape,_⟩,_⟩,_⟩,_⟩,_⟩,_⟩,positive⟩,cap⟩,first⟩,last⟩ := good
  obtain ⟨_,_,_,_,step,_,_,_,_,bid,ask⟩ := shape
  have pos : 0 < Wire.read x 201 8 := step.1
  have lad : Ladder x (base o) (count x o) := by
    unfold base count
    split
    · exact ask
    · exact bid
  have left : capacity x o ≤ depth x (base o) (count x o) - o.consumed :=
    Nat.min_le_left _ _
  rw [MakerQuoteLot.price pos] at first last
  exact ⟨pos,fun _ => inside lad (by omega) first last⟩

theorem bounds (good : MakerQuoteRule.valid x o = true) (le : n ≤ o.lots) :
    (n : Int) ≤ gross x o n ∧ gross x o n ≤ n * (1000000 : Int) := by
  induction n with
  | zero => simp [gross]
  | succ n ih =>
    have one := (priced_lots good).2 n le
    have pre := ih (by omega)
    rw [sum_step]
    omega

theorem quote (good : MakerQuoteRule.valid x o = true) :
    (cost x o o.lots).toNat = (gross x o o.lots).toNat ∧
    o.lots ≤ (cost x o o.lots).toNat ∧ (cost x o o.lots).toNat ≤ o.lots * 1000000 := by
  rw [exact (priced_lots good).1]
  have b := bounds good (Nat.le_refl o.lots)
  omega

end Program.MakerQuoteTotal
