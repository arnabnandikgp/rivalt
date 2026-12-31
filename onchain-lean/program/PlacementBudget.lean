import PlacementCost

/-! Reader for the pricing scratch space. Offsets 0 and 16 contain
the two portfolio margin numerators in price quanta times basis points.
Offset 32 holds the increase in loss in ticks. Offset 48 is the old loss
in ticks less any funded fraction, floored at zero. No collection here. -/
namespace Program.PlacementBudget
open LeanSVM

@[inline] def extra (old next : Ptr) : Ptr :=
  if old < next then next-old else 0

@[inline] def cover (net cash total initial : Ptr) (restricted reduce : Bool) : SolanaM Ptr := do
  if reduce then return total
  SolanaM.require (!restricted && initial <= cash-total) 6012
  let loss ← Collect.ceiling net 1000000000000
  SolanaM.require (loss <= cash-total-initial) 6012
  return total

@[inline] def finish (p cash prior fee old next change : Ptr) (restricted reduce : Bool) :
    SolanaM Ptr := do
  let subtotal ← PlacementCost.fund cash prior (extra old next) fee
  SolanaM.require (change <= cash-subtotal) 6012
  cover (p+48) cash (subtotal+change) old restricted reduce

@[inline] def reserve (p cash prior fee : Ptr) (restricted reduce : Bool) : SolanaM Ptr := do
  let old ← Collect.ceiling p 10000000000
  let next ← Collect.ceiling (p+16) 10000000000
  let change ← Collect.ceiling (p+32) 1000000000000
  finish p cash prior fee old next change restricted reduce

end Program.PlacementBudget
