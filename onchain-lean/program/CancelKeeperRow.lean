import CancelKeeperTotals
import PlacementPortfolio
import Collect

namespace Program.CancelKeeperRow
open LeanSVM

/-- The code for malformed position data in Slot::financial is
Arithmetic. Reuse the position formula with that caller's error. -/
@[inline] def coefficient (p : Ptr) : SolanaM Unit := do
  SolanaM.require (Activate.inRange (← loadU64 p 0) (← loadU64 p 8)
    0x85acef8100000000 0x4ee2d6d415b) 6010

@[noinline] def position (slot size : Ptr) (short : Bool) : SolanaM Unit := do
  SolanaM.require (size <= 100000000) 6010
  coefficient (slot+44)
  coefficient (slot+60)
  if size == 0 then
    SolanaM.require ((← Wide.zero (slot+12)) && (← Wide.zero (slot+28))) 6010
  else
    let buf ← stackAlloc 48
    Wide.scale buf
    Wide.times buf buf size
    Wide.abs (buf+16) (slot+12)
    Wide.abs (buf+32) (slot+28)
    SolanaM.require ((← Wide.sign (slot+12)) == short &&
      ((← loadU64 buf 24) > 0 || (← loadU64 buf 16) >= size * 1000000) &&
      !(← Wide.less buf (buf+16)) && !(← Wide.less buf (buf+32)) &&
      (← Collect.multiple (buf+16) 1000000) && (← Collect.multiple (buf+32) size)) 6010

@[noinline] def add (p slot snapshot : Ptr) (seen : Bool) : SolanaM Bool := do
  let q ← loadU64 slot 4
  let size := PlacementPortfolio.size q
  let short := q >= 0x8000000000000000
  position slot size short
  let price ← loadU64 snapshot 135
  let rate := (← loadU16 snapshot 179).toUInt64
  CancelKeeperTotals.append p slot snapshot size price rate short
  return seen || q != 0

/-- Session follows the last used slot in the serialized margin.
Only the cross keeper path needs a session. -/
@[noinline] def session (margin : Ptr) : SolanaM Unit := do
  let count := (← loadU32 margin 150).toUInt64
  SolanaM.require ((← loadU64 (margin+154+count*96) 0) != 0) 6001

@[noinline] def assess (p cash total : Ptr) (sorted seen : Bool) : SolanaM Unit := do
  SolanaM.require (cash <= 1000000000000000 && total <= cash && sorted) 6027
  CancelKeeperTotals.finish p seen

end Program.CancelKeeperRow
