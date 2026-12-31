import PlacementDivision

namespace Program.PlacementClose
open LeanSVM

@[noinline] def ticks (dst lots limit : Ptr) (short : Bool) : SolanaM Unit := do
  Wide.product dst lots limit
  Wide.times dst dst 1000000
  if short then Wide.negate dst dst

@[inline] def realized (dst work basis old lots limit : Ptr) (short buy : Bool) :
    SolanaM Unit := do
  if old != 0 && short == buy then
    let closed := if lots < old then lots else old
    PlacementDivision.portion work basis closed old short
    ticks dst closed limit short
    Wide.sub dst dst work
  else Wide.set dst 0 0

end Program.PlacementClose
