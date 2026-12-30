import PlacementSlot
import PlaceExit

/-! Commit after flat-market pricing. A cross caller has found its slot or
owns an empty portfolio. An isolated caller has no old or new tick entry.
No other tick or risk accounts are consumed by this path. -/
namespace Program.PlacementPosting
open LeanSVM

@[noinline] def first (ma : Ptr) (market : UInt32) : SolanaM Unit := do
  let p := ma+154
  storeU32 p 0 market
  storeU64 p 4 0
  storeU64 p 12 0
  storeU64 p 20 0
  storeU64 p 28 0
  storeU64 p 36 0
  storeU64 p 44 0
  storeU64 p 52 0
  storeU64 p 60 0
  storeU64 p 68 0
  storeU64 p 76 1
  storeU64 p 84 0
  storeU32 p 92 0
  storeU64 p 96 0
  storeU32 ma 150 1

@[noinline] def record (r slot : Ptr) : SolanaM Unit := do
  let live ← loadU32 slot 92
  storeU8 r 81 (if live == 0 then 0 else 2)
  memset (r+82) 0 26

@[noinline] def book (ma r slot previous held total : Ptr)
    (packed opening complete : Bool) : SolanaM Unit := do
  PlacementSlot.change slot previous held total packed opening
  PlaceExit.finish ma r packed complete
  if packed then record r slot else storeU64 ma 91 total

@[noinline] def write (dst ix margin r signer id gen revision risk total : Ptr)
    (bump : UInt8) (packed : Bool) : SolanaM Unit := do
  let index := id &&& 15
  if packed then PlaceRow.mark dst index true
  let row := if packed then dst+109+390*index else dst
  PlaceNotify.persist row ix margin (r+10) signer id gen revision risk total bump packed

end Program.PlacementPosting
