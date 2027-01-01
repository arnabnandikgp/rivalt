import FillSplit
import RouteCheck

namespace Program.FillCheck
open LeanSVM

/-- A read-only decision on one allocation once the signed instruction
kind and participant images have been selected. This component only
classifies success. The entry controls error order and quote selection. -/
@[inline] def test (ix len signing market actor margin record risk gen slot now : Ptr)
    (explicit : Bool) (a b c x y z : Ptr) : SolanaM Unit := do
  let n ← FillIntent.span ix len
  RouteCheck.verify ix signing market actor margin record risk gen slot now
  FillIntent.candidates ix n explicit
  SolanaM.require (← FillSplit.bound ix n explicit a b c) 6026
  SolanaM.require (← FillIntent.priced ix a b c x y z) 6026

end Program.FillCheck
