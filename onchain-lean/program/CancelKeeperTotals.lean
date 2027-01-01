import PlacementTotals

namespace Program.CancelKeeperTotals
open LeanSVM

/-- A dedicated 96-byte scratch area. Store the unrounded maintenance
weight at 0 and signed equity at 48. Only the last two cells are
temporaries. The caller validates bounds and supplies whole cash. -/
@[inline] def start (p cash : Ptr) : SolanaM Unit := do
  Wide.set p 0 0
  Wide.product (p+48) cash 1000000000000

@[noinline] def append (p slot snapshot size price maintenance : Ptr)
    (short : Bool) : SolanaM Unit := do
  PlacementTotals.weighted (p+80) size price maintenance
  Wide.add p p (p+80)
  PlacementTotals.claim (p+64) slot snapshot size price short
  Wide.add (p+48) (p+48) (p+64)

/-- Each price quantum contributes 1,000,000 index ticks. Comparing
against maintenance in ticks therefore needs a factor of exactly 100.
The unsigned comparison is relevant only for nonnegative equity. -/
@[noinline] def finish (p : Ptr) (exposed : Bool) : SolanaM Unit := do
  Wide.times (p+80) p 100
  let negative ← Wide.sign (p+48)
  let above ← Wide.less (p+80) (p+48)
  SolanaM.require (negative || (exposed && !above)) 6001

end Program.CancelKeeperTotals
