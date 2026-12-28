import CollectLeg

namespace Program.CollectAmounts
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)

/-! Trading and funding are signed quantities. This step nets only realized
trading and funding. No part of the open mark becomes spendable. -/
def net (x : Row) := x.leg.trading + pending x

structure Admitted (x : Row) : Prop where
  leg : validLeg x.leg = true
  index : within x.index priceLimit = true

theorem limits {x : Row} (h : Admitted x) :
    (x.leg.q*x.index).natAbs ≤ 10^29 ∧ (pending x).natAbs < 2^127 ∧
    (net x).natAbs < 2^127 := by
  obtain ⟨leg,idx⟩ := h
  have size := ((CollectLeg.valid _).mp leg).1
  simp only [validLeg,List.all_cons,List.all_nil,within,priceLimit,coefficientLimit,
    Bool.and_eq_true,decide_eq_true_eq] at leg idx
  have prod : (x.leg.q*x.index).natAbs ≤ 10^29 := by
    rw [Int.natAbs_mul]
    have bound := Nat.mul_le_mul size (by omega : x.index.natAbs ≤ 10^21)
    exact bound
  unfold net pending
  omega

theorem difference (x y : Int) : (2^128 + pack x - pack y) % 2^128 = pack (x-y) := by
  unfold pack
  omega

theorem opposite (x : Int) : (2^128 - pack x) % 2^128 = pack (-x) := by
  simpa only [show pack 0 = 0 by rfl,Nat.add_zero,Int.zero_sub] using difference 0 x

theorem flip (x : Int) (n : Nat) (neg : Bool) (q : Int) (count : n = q.natAbs)
    (sign : neg = true ↔ q < 0) :
    (if neg then -(x * (n : Int)) else x * (n : Int)) = q*x := by
  rw [Int.mul_comm q]
  cases neg
  · have eq : (n : Int) = q := by simp at sign;omega
    rw [eq];rfl
  · have eq : -(n : Int) = q := by simp at sign;omega
    rw [← Int.mul_neg,eq];rfl

theorem owing {x : Row} (lt : net x < 0) :
    (settled x).trading = 0 ∧ (settled x).funding = 0 ∧ due x = -(net x) := by
  simp only [settled,due,net] at *
  omega

theorem owesTrade {x : Row} (ge : 0 ≤ net x) (t : x.leg.trading < 0) :
    (settled x).trading = 0 ∧ (settled x).funding = net x ∧ due x = 0 := by
  simp only [settled,due,net] at *
  omega

theorem owesFunding {x : Row} (ge : 0 ≤ net x) (f : pending x < 0) :
    (settled x).trading = net x ∧ (settled x).funding = 0 ∧ due x = 0 := by
  simp only [settled,due,net] at *
  omega

theorem both {x : Row} (t : 0 ≤ x.leg.trading) (f : 0 ≤ pending x) :
    (settled x).trading = x.leg.trading ∧ (settled x).funding = pending x ∧ due x = 0 := by
  simp only [settled,due]
  omega

end Program.CollectAmounts
