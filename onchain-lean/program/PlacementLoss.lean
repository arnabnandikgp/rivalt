import PlacementWeights

namespace Program.PlacementLoss
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (Row initial unit)
open PlacementPreview (dimensions sound)
open RestingPrice (negative delta eligible)
open CollectCeiling (charge)
variable {x : Row} {xs pre post : List Row} {cash fraction prior qty limit : Int}

/-- Actual pre-trade losses, including pending funding. Using the loss
after debt collection here would wrongly give credit for unpaid debits. -/
def loss (x : Row) : Nat := (-(Rivalt.Risk.claim x.leg x.price x.index)).toNat

def losses (xs : List Row) := (xs.map loss).sum

def net (xs : List Row) (fraction : Int) := ((losses xs : Int)-fraction).toNat

theorem sum (xs : List Row) : (losses xs : Int) = -(xs.map negative).sum := by
  induction xs with
  | nil => simp [losses]
  | cons x xs ih =>
    rw [show losses (x::xs) = loss x + losses xs by simp [losses],Int.natCast_add,ih,
      List.map_cons,List.sum_cons,negative,loss]
    omega

theorem covered (xs : List Row) (cash fraction held margin : Int) (frac : fraction < unit) :
    held + margin + (charge (net xs fraction) 1000000000000 : Int) ≤ cash ↔
    margin * unit ≤ eligible (cash*unit+fraction) held xs := by
  have nonpos := Int.natCast_nonneg (losses xs)
  rw [sum] at nonpos
  rw [(CollectCeiling.whole _).2,eligible,net,sum]
  unfold unit at *
  omega

theorem change (ok : dimensions (pre ++ x::post) cash fraction prior qty limit = true) :
    (delta x qty limit).toNat ≤ 10^29 ∧
    charge (delta x qty limit).toNat 1000000000000 < 2^64 ∧
    (charge (delta x qty limit).toNat 1000000000000 : Int) =
      Rivalt.Cash.atoms (delta x qty limit) := by
  obtain ⟨_,lo,hi,a,b,_⟩ := PlacementPreview.scale ok
  simp only [dimensions,Bool.and_eq_true,List.all_eq_true] at ok
  have rates := (PlacementPreview.soundIff.mp (ok.2 x (by simp))).2
  unfold CollectRow.Rates at rates
  simp only [Portfolio.priceLimit,Portfolio.quantum] at a b rates
  have q : qty.natAbs ≤ 10^8 := by omega
  have diff : (x.price-limit).natAbs ≤ 10^21 := by omega
  have mul := Nat.mul_le_mul q diff
  rw [← Int.natAbs_mul] at mul
  have size : (delta x qty limit).toNat ≤ 10^29 := by dsimp only [delta];omega
  refine ⟨size,?_,?_⟩
  · unfold charge
    split <;> omega
  · have pos : 0 ≤ delta x qty limit := Int.le_max_left _ _
    rw [(CollectCeiling.whole _).1,Int.toNat_of_nonneg pos]

end Program.PlacementLoss
