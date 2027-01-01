import PlacementAddresses
import Individual

namespace Program.CancelLookup
open LeanSVM
open AccountView (dataPtr keyPtr)

/-- Both order forms match the execution record's financial key and the
listing's market ID. All three inputs here are data pointers. -/
@[inline] def link (row rec market : Ptr) : SolanaM Unit := do
  requireKeyEq (row+50) (rec+10) 6025
  SolanaM.require ((← loadU32 row 148) == (← loadU32 market 42)) 6025

@[inline] def identity (row margin account derived : Ptr) (bump : UInt8) : SolanaM Unit := do
  requireKeyEq (row+10) margin 6025
  SolanaM.require ((← loadU8 row 8) == 7 && (← loadU8 row 9) == bump) 6025
  requireKeyEq account derived 6025

/-- Individual cancellation. Inputs are account cursors and the program
ID pointer. Decode the entire stored order before looking up its PDA.
The stored order supplies the ID for individual cancellation.
The caller checks liveness and consumes the signed revision later. -/
@[noinline] def read (order market ma rec pid : Ptr) : SolanaM Ptr := do
  PlacementAddresses.destination order pid false
  let row := dataPtr order
  let tail ← Individual.fields row
  let target ← stackAlloc 40
  let bump ← PlacementAddresses.legacy target pid (keyPtr ma) (row+42)
  identity row (keyPtr ma) (keyPtr order) target bump
  link row (dataPtr rec) (dataPtr market)
  return tail

end Program.CancelLookup
