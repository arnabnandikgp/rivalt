import MakerQuoteSkew

namespace Program.MakerQuoteLot
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRule (Order inventory potential cost base offsets marginal)
open MakerQuoteSkew (total change)
open MakerQuoteArea (spread)
variable {x : Bytes} {o : Order} {j k : Nat}

/-- Signed distance along the trade increases on each lot on either side. -/
def origin (x : Bytes) (o : Order) :=
  let target := RiskWire.signed x 193 8
  if o.side = 0 then target - o.inventory else o.inventory - target

def adjustment (x : Bytes) (o : Order) (j : Nat) : Int :=
  (spread x (base o) (o.consumed+j) : Int) +
    (Wire.read x 209 8 : Int) * change (Wire.read x 201 8) (origin x o + j)

theorem atLot (x : Bytes) (o : Order) (j : Nat) :
    potential x (inventory o j) =
      (Wire.read x 209 8 : Int) * total (Wire.read x 201 8) (origin x o + j).natAbs := by
  have e : (inventory o j - RiskWire.signed x 193 8).natAbs = (origin x o + j).natAbs := by
    simp only [inventory,origin]
    split <;> omega
  simp only [potential,e,total]

theorem moved (ok : 0 < Wire.read x 201 8) (o : Order) (j : Nat) :
    potential x (inventory o (j+1)) - potential x (inventory o j) =
      (Wire.read x 209 8 : Int) * change (Wire.read x 201 8) (origin x o + j) := by
  rw [atLot,atLot,← Int.mul_sub,Int.natCast_add,Int.natCast_one,← Int.add_assoc,
    MakerQuoteSkew.difference ok]

theorem price (ok : 0 < Wire.read x 201 8) (o : Order) (j : Nat) :
    marginal x o j = if o.side = 0 then (o.anchor : Int) + adjustment x o j
      else (o.anchor : Int) - adjustment x o j := by
  have inc : (offsets x (base o) (o.consumed+(j+1)) : Int) =
      offsets x (base o) (o.consumed+j) + (spread x (base o) (o.consumed+j) : Int) := by
    rw [← Nat.add_assoc,MakerQuoteArea.step,Int.natCast_add]
  have face : (o.anchor : Int) * ((j+1 : Nat) : Int) =
      (o.anchor : Int)*j + o.anchor := by rw [Int.natCast_add,Int.natCast_one,Int.mul_add,Int.mul_one]
  have skew := moved ok o j
  simp only [marginal,cost,inc,face,adjustment]
  split <;> omega

def count (x : Bytes) (o : Order) := Wire.read x (if o.side = 0 then 234 else 233) 1

theorem monotone (lad : MakerShape.Ladder x (base o) (count x o)) (le : j ≤ k)
    (bound : o.consumed+k < MakerShape.depth x (base o) (count x o)) :
    adjustment x o j ≤ adjustment x o k := by
  unfold adjustment
  apply Int.add_le_add
  · exact Int.ofNat_le.mpr (MakerQuoteSlope.monotone lad (by omega) bound)
  · exact Int.mul_le_mul_of_nonneg_left (MakerQuoteSkew.monotone _ (by omega))
      (Int.natCast_nonneg _)

end Program.MakerQuoteLot
