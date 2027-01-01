import PlacementFlat

/-! Placement on schema 7 local-unified. The harness supplies height
from the signed invocation path. See F074. -/
namespace Program.PlacementEntry
open LeanSVM

@[noinline] def access (height count margin : Ptr) (packed : Bool) : SolanaM Unit := do
  SolanaM.require (height == 1) 6025
  SolanaM.require (count <= 74) 6011
  SolanaM.require ((← loadU8 margin 78) == (if packed then 0 else 1)) 6006

@[inline] def fixed (actor domain signing market state risk layout ma record order pid : Ptr) :
    SolanaM Unit := do
  requireNonDup actor
  requireSigner actor
  Create.domainRecord domain pid
  PlacementHeaders.signing domain signing pid
  PlacementHeaders.listing domain market state pid
  PlacementHeaders.snapshot domain market risk pid
  PlacementHeaders.layout domain market layout pid
  PlacementHeaders.financial domain ma record pid
  requireNonDup order 2040
  requireWritable order

@[inline] def place (actor domain signing market state risk layout ma record order first
    ix len pid count : Ptr) (packed : Bool) : SolanaM Unit := do
  PlacementAddresses.destination order pid packed
  let clock ← stackAlloc 40
  Owner.check ((← getClock clock) == 0)
  if packed then
    PlacementFlat.page true true ix len (AccountView.dataPtr order) (AccountView.keyPtr order)
      (AccountView.keyPtr ma) (AccountView.dataPtr signing) (AccountView.dataPtr market)
      (AccountView.keyPtr actor) (AccountView.dataPtr ma) (AccountView.dataPtr record)
      (AccountView.dataPtr risk) (AccountView.dataPtr state) (AccountView.dataPtr layout) clock
      first (count-10) pid
  else
    PlacementFlat.portfolio domain first ix len (AccountView.dataPtr order) (AccountView.keyPtr order)
      (AccountView.keyPtr ma) (AccountView.dataPtr signing) (AccountView.dataPtr market)
      (AccountView.keyPtr actor) (AccountView.dataPtr ma) (AccountView.dataPtr record)
      (AccountView.dataPtr risk) (AccountView.dataPtr state) clock (count-10) pid

@[inline] def request (actor domain signing market state risk layout ma record order first
    ix len pid count height : Ptr) : SolanaM Unit := do
  SolanaM.require (len >= 8) Err.invalidInstructionData
  let packed := (← loadU64 ix 0) == PlaceWire.tag true
  let _ ← PlaceWire.decode ix len packed
  fixed actor domain signing market state risk layout ma record order pid
  access height count (AccountView.dataPtr ma) packed
  place actor domain signing market state risk layout ma record order first ix len pid count packed

@[noinline] def run (input height : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  SolanaM.require (count >= 10) Err.notEnoughAccountKeys
  let (actor,domain,signing,market,state,risk,layout,ma,record,ix,pid) ← Input.parse9 input
  let order ← AccountView.nextCursor record
  let first ← AccountView.nextCursor order
  request actor domain signing market state risk layout ma record order first ix.ptr ix.len pid count height

end Program.PlacementEntry
