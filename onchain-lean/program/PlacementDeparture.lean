import Tick
import PlacementGate
import PlacementPosting

/-! A packed placement with a live order is always outside the
tick index. On the first order remove its old indexed contribution. -/
namespace Program.PlacementDeparture
open LeanSVM

@[noinline] def setup (ctx pid first n used : Ptr) : SolanaM Unit := do
  storeU64 ctx 0 pid
  storeU64 ctx 24 n
  storeU64 ctx 32 used
  storeU64 ctx 152 first

@[noinline] def prepare (ctx r ip layout : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU32 r 75) == (← loadU32 layout 42) &&
    (← loadU16 r 79) < (← loadU16 layout 54)) 6023
  let q ← loadU64 ip 57
  Collect.position (ip+53) (PlacementPortfolio.size q) (PlacementDraft.short q)
  Tick.before ctx r ip layout

@[noinline] def emit (r member next : Ptr) : SolanaM Unit := do
  let p ← stackAlloc 184
  Owner.seed p 0 (p+16) 163
  storeU64 (p+16) 0 0x69ba7d4503072022
  storeU8 (p+16) 8 7
  memcpy (p+16+9) (r+42) 32
  memcpy (p+16+41) (r+75) 6
  memcpy (p+16+47) (r+10) 32
  storeU64 (p+16) 79 next
  memcpy (p+16+87) member 75
  storeU8 (p+16) 162 0
  sysLogData p 1

@[noinline] def movement (ctx r next : Ptr) : SolanaM Unit := do
  if (← loadU8 ctx 240) == 1 then
    let page ← inputAddr (← loadU64 ctx 416) 4393
    Tick.depart page (ctx+240)
    emit r (ctx+240) next
  else PlaceExit.movement r next

@[noinline] def finish (ctx ma r slot : Ptr) : SolanaM Unit := do
  let seq ← loadU64 r 108
  let parent ← loadU64 ma 101
  let nonce ← loadU64 r 116
  SolanaM.require (seq != 0xffffffffffffffff) 6010
  movement ctx r (seq+1)
  PlaceExit.counters ma r seq parent nonce
    (PlacementExtras.complete (← loadU64 ctx 24) (← loadU64 ctx 32))
  PlacementPosting.record r slot

end Program.PlacementDeparture
