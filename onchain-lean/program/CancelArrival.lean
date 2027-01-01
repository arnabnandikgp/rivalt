import CancelMovement
import PlaceExit

namespace Program.CancelArrival
open LeanSVM

/-- Membership was deferred while orders were open. The 163-byte event
has no before member and one 75-byte after member. -/
@[noinline] def emit (r member next : Ptr) : SolanaM Unit := do
  let p ← stackAlloc 184
  Owner.seed p 0 (p+16) 163
  storeU64 (p+16) 0 0x69ba7d4503072022
  storeU8 (p+16) 8 7
  memcpy (p+16+9) (r+42) 32
  memcpy (p+16+41) (r+75) 6
  memcpy (p+16+47) (r+10) 32
  storeU64 (p+16) 79 next
  storeU8 (p+16) 87 0
  memcpy (p+16+88) member 75
  sysLogData p 1

@[noinline] def move (ctx r layout next : Ptr) : SolanaM Unit := do
  if (← loadU8 ctx 240) == 1 then
    let page ← inputAddr (← loadU64 ctx 416) 4393
    Tick.arrive page (ctx+240) (← loadU64 layout 56) false
    emit r (ctx+240) next
  else PlaceExit.movement r next

/-- The plan checks that sequence+1 fits. The movement event carries that
next number. The actual increment follows remaining-account coverage. -/
@[noinline] def finish (ctx r layout : Ptr) : SolanaM Unit := do
  let seq ← loadU64 r 108
  move ctx r layout (seq+1)
  memcpy (r+81) (ctx+240) 27

@[noinline] def run (ctx r ip layout : Ptr) : SolanaM Unit := do
  CancelMovement.plan ctx r ip layout
  finish ctx r layout

end Program.CancelArrival
