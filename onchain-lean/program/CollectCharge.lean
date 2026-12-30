import CollectCeiling

namespace Program.CollectCharge
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Portfolio WideMemory OwnerEvents CollectCeiling

/-! Prefix amounts are in ticks. Bill only the difference of the
two rounded totals, even when a positive debt adds no whole atom. -/
def billed (v : Nat) := charge v 1000000000000

def delta (paid d : Nat) := billed (paid + d) - billed paid

def surplus (total paid d : Nat) :=
  if 0 < d ∧ paid + d = total then billed total * 1000000000000 - total else 0

structure Budget (total paid d : Nat) : Prop where
  bound : paid + d ≤ total
  funded : billed total ≤ 1000000000000000

theorem round (x : Nat) :
    x ≤ billed x * 1000000000000 ∧ billed x * 1000000000000 < x + 1000000000000 := by
  have h := (whole x).2
  unfold Portfolio.unit at h
  unfold billed
  omega

theorem monotone {x y : Nat} (h : x ≤ y) : billed x ≤ billed y := by
  have := round x
  have := round y
  omega

variable {total paid d : Nat}

theorem Budget.limits (h : Budget total paid d) :
    paid + d < 2^128 ∧ billed paid ≤ billed (paid+d) ∧
    billed (paid+d) < 2^64 ∧ surplus total paid d < 1000000000000 := by
  have a := monotone h.bound
  have b := monotone (Nat.le_add_right paid d)
  have := round total
  obtain ⟨_,_⟩ := h
  unfold surplus
  split <;> omega

theorem approved {cash held amount available : Int} {xs : List Row} {ys : List Collection}
    (h : plan cash held amount xs = some (available,ys)) :
    billed (debt xs).toNat ≤ 1000000000000000 := by
  obtain ⟨cap,hr,ha,_,_,_,_,eq,_⟩ := admission.mp h
  have f := (funded h).1
  have k := (whole (debt xs).toNat).1
  rw [Int.toNat_of_nonneg (nonnegative xs)] at k
  change cash ≤ 1000000000000000 at cap
  unfold billed
  omega

theorem part {cash held amount available : Int} {xs tail : List Row}
    {x : Row} {ys : List Collection}
    (h : plan cash held amount (xs ++ x :: tail) = some (available,ys)) :
    Budget (debt (xs ++ x :: tail)).toNat (debt xs).toNat (due x).toNat := by
  refine ⟨?_, approved h⟩
  have := nonnegative xs
  have := nonnegative tail
  have : 0 ≤ due x := Int.le_max_left _ _
  simp only [debt, List.map_append, List.map_cons, List.sum_append, List.sum_cons] at *
  omega

theorem row (total paid : Nat) (x : Row) (tail : List Row) :
    distribute total paid (x :: tail) =
    ⟨x.market,settled x,delta paid (due x).toNat,due x,surplus total paid (due x).toNat⟩ ::
      distribute total (paid + due x) tail := by
  have hx : 0 ≤ due x := Int.le_max_left _ _
  have eq (k : Nat) : (billed k : Int) = Rivalt.Cash.atoms k := (whole k).1
  have a := eq (paid+(due x).toNat)
  rw [Int.natCast_add,Int.toNat_of_nonneg hx] at a
  have m := monotone (Nat.le_add_right paid (due x).toNat)
  have r := round total
  rw [distribute,← a,← eq paid,← eq total]
  unfold delta surplus Portfolio.unit
  simp only [List.cons.injEq, Collection.mk.injEq, and_true, true_and]
  constructor
  · omega
  · split <;> split <;> omega

end Program.CollectCharge
