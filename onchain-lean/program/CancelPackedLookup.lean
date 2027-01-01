import CancelLookup
import CancelPick

namespace Program.CancelPackedLookup
open LeanSVM
open AccountView (dataPtr keyPtr)

/-- Reject zero sequence numbers and reserved locations before reading
a page or invoking an address service. -/
@[inline] def locate (id : Ptr) : SolanaM Unit :=
  SolanaM.require (id >= 64 && (id &&& 63) < 32) 6025

@[inline] def tag (page : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 page 0) == 0xcb1bdbbd451a106e) 6004

@[inline] def identity (page margin financial account derived : Ptr) (bump : UInt8) :
    SolanaM Unit := do
  SolanaM.require ((← loadU8 page 8) == 1 && (← loadU8 page 9) == bump &&
    (← loadU8 page 106) < 2) 6025
  requireKeyEq account derived 6025
  requireKeyEq (page+10) margin 6025
  requireKeyEq (page+42) financial 6025

/-- The signed packed ID selects the row. Rust derives the page address
from its own header fields before comparing them with the fixed accounts.
The caller has already checked the instruction length and packed mode. -/
@[noinline] def read (order market ma rec pid ix : Ptr) : SolanaM Ptr := do
  let id ← loadU64 ix 16
  locate id
  PlacementAddresses.destination order pid true
  let page := dataPtr order
  tag page
  let target ← stackAlloc 40
  let bump ← PlacementAddresses.page target pid (page+10) (page+42) (page+106)
  identity page (keyPtr ma) (dataPtr rec+10) (keyPtr order) target bump
  let tail ← CancelPick.select page id
  CancelLookup.link (CancelPick.row page id) (dataPtr rec) (dataPtr market)
  return tail

end Program.CancelPackedLookup
