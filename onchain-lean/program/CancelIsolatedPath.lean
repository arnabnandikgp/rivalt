import CancelKeeperWalk
import CancelIsolated
import CancelArrival
import CancelPagePost
import CancelRights
import CancelSequence
import CancelSlot

namespace Program.CancelIsolatedPath
open LeanSVM

/-- Validate the original contribution before membership. The loader
already checked the order-count and deferred-membership relation. -/
@[noinline] def prior (ctx r ip layout : Ptr) : SolanaM Unit := do
  let q ← loadU64 ip 57
  CancelKeeperRow.position (ip+53) (PlacementPortfolio.size q) (q >= 0x8000000000000000)
  let cash ← loadU64 ip 45
  let fraction ← loadU64 ip 149
  SolanaM.require (fraction < 1000000000000 && (cash < 1000000000000000 ||
    (cash == 1000000000000000 && fraction == 0))) 6013
  SolanaM.require ((← loadU32 r 75) == (← loadU32 layout 42) &&
    (← loadU16 r 79) < (← loadU16 layout 54)) 6023
  Tick.before ctx r ip layout

@[inline] def commit (ctx m r ip layout tail revision total : Ptr) : SolanaM Ptr := do
  let next ← CancelFunds.release tail revision total
  let pos ← inputAddr (ip+53) 96
  CancelSlot.change pos (total-next)
  CancelArrival.run ctx r ip layout
  let done := PlacementExtras.complete (← loadU64 ctx 24) (← loadU64 ctx 32)
  CancelSequence.advance m r done
  return next

@[inline] def persist (page id tail revision next : Ptr) (expired packed : Bool) : SolanaM Unit := do
  if packed then CancelPagePost.write page id tail revision next expired
  else CancelSave.signal page tail revision next expired false

@[inline] def run (corrected packed : Bool)
    (actor domain listing layout m k r page row tail id revision clock height now first n pid : Ptr) :
    SolanaM Unit := do
  let expired ← CancelRights.expired row height now
  let i ← CancelIsolated.load first n k r listing pid
  let acc ← Input.skipAccounts first i
  let ip := AccountView.dataPtr acc
  let ctx ← stackAlloc 424
  PlacementMarkets.setup ctx domain pid first n clock
  storeU64 ctx 32 (1 <<< i)
  prior ctx r ip layout
  let total ← loadU64 ip 137
  CancelFunds.active tail
  if ← CancelRights.keeper corrected actor m now expired then
    CancelKeeperWalk.isolated ctx ip total
  let next ← commit ctx m r ip layout tail revision total
  persist page id tail revision next expired packed

end Program.CancelIsolatedPath
