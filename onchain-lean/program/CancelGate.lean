import PlacementHeaders

namespace Program.CancelGate
open LeanSVM

@[inline] def listing (domain market pid : Ptr) : SolanaM Unit := do
  Create.marketRecord market pid
  requireKeyEq (AccountView.dataPtr market+10) (AccountView.keyPtr domain) 2001

/-- Order ownership, account kind and logical row identity are checked
by the destination reader after this common fixed prefix. -/
@[inline] def fixed (actor domain market layout ma rec order pid : Ptr) : SolanaM Unit := do
  requireNonDup actor
  requireSigner actor
  Create.domainRecord domain pid
  listing domain market pid
  PlacementHeaders.layout domain market layout pid
  PlacementHeaders.financial domain ma rec pid
  requireNonDup order 2040
  requireWritable order

/-- Count includes seven fixed slots. The independent alias check over
the remaining accounts is outside this gate. Individual orders allow
either mode and the financial header has already bounded mode by one. -/
@[inline] def access (height count margin : Ptr) (packed : Bool) : SolanaM Unit := do
  SolanaM.require (height == 1) 6025
  SolanaM.require (count <= 71) 6011
  SolanaM.require (!packed || (← loadU8 margin 78) == 0) 6006

@[inline] def check (actor domain market layout ma rec order pid height count : Ptr)
    (packed : Bool) : SolanaM Unit := do
  SolanaM.require (count >= 7) Err.notEnoughAccountKeys
  fixed actor domain market layout ma rec order pid
  access height count (AccountView.dataPtr ma) packed

end Program.CancelGate
