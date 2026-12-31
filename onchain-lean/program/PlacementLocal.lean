import PlacementFlat

/-! Contract-test entry only. The harness supplies invocation height.
See F074. The portfolio entry resolves sibling witnesses. -/
namespace Program.PlacementLocal
open LeanSVM

@[inline] def family (active indexed multi : Bool) (input height : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  SolanaM.require (count >= 10) Err.notEnoughAccountKeys
  SolanaM.require (count <= 74) 6011
  let (actor,domain,signing,market,state,risk,layout,ma,record,ix,pid) ← Input.parse9 input
  let order ← AccountView.nextCursor record
  let first ← AccountView.nextCursor order
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  let packed := (← loadU64 ix.ptr 0) == PlaceWire.tag true
  requireNonDup actor
  requireSigner actor
  Create.domainRecord domain pid
  PlacementHeaders.signing domain signing pid
  PlacementHeaders.listing domain market state pid
  PlacementHeaders.snapshot domain market risk pid
  PlacementHeaders.layout domain market layout pid
  PlacementHeaders.financial domain ma record pid
  PlacementAddresses.destination order pid packed
  SolanaM.require (height == 1) 6025
  let clock ← stackAlloc 40
  Owner.check ((← getClock clock) == 0)
  if packed then
    PlacementFlat.page active indexed ix.ptr ix.len (AccountView.dataPtr order) (AccountView.keyPtr order)
      (AccountView.keyPtr ma) (AccountView.dataPtr signing) (AccountView.dataPtr market)
      (AccountView.keyPtr actor) (AccountView.dataPtr ma) (AccountView.dataPtr record)
      (AccountView.dataPtr risk) (AccountView.dataPtr state) (AccountView.dataPtr layout) clock
      first (count-10) pid
  else if multi then
    PlacementFlat.portfolio domain first ix.ptr ix.len (AccountView.dataPtr order) (AccountView.keyPtr order)
      (AccountView.keyPtr ma) (AccountView.dataPtr signing) (AccountView.dataPtr market)
      (AccountView.keyPtr actor) (AccountView.dataPtr ma) (AccountView.dataPtr record)
      (AccountView.dataPtr risk) (AccountView.dataPtr state) clock (count-10) pid
  else
    PlacementFlat.individual active ix.ptr ix.len (AccountView.dataPtr order) (AccountView.keyPtr order)
      (AccountView.keyPtr ma) (AccountView.dataPtr signing) (AccountView.dataPtr market)
      (AccountView.keyPtr actor) (AccountView.dataPtr ma) (AccountView.dataPtr record)
      (AccountView.dataPtr risk) (AccountView.dataPtr state) clock (count-10) pid

@[noinline] def run (input height : Ptr) : SolanaM Unit := family false false false input height

@[noinline] def preview (input height : Ptr) : SolanaM Unit := family true false false input height

@[noinline] def movement (input height : Ptr) : SolanaM Unit := family true true false input height

def indexed (input : Ptr) : SolanaM Unit := movement input 1

def active (input : Ptr) : SolanaM Unit := preview input 1

@[noinline] def allMarkets (input height : Ptr) : SolanaM Unit := family true true true input height

def portfolio (input : Ptr) : SolanaM Unit := allMarkets input 1

def direct (input : Ptr) : SolanaM Unit := run input 1

end Program.PlacementLocal
