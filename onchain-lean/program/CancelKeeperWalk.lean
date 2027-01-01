import CancelKeeperRow
import PlacementMarkets
import PlacementExtras

namespace Program.CancelKeeperWalk
open LeanSVM

/-- Read all snapshots in slot order. Carry any ordering failure to the
portfolio decision after all snapshot and position checks, as in Rust.
ctx+16 stores the ordering failure and ctx+80 records any nonzero lot. -/
@[noinline] def visit (ctx ma i : Ptr) : SolanaM Unit := do
  let pos ← inputAddr (PlacementInsert.ptr ma i) 96
  let risk ← Collect.snapshot ctx pos
  let seen ← CancelKeeperRow.add (ctx+160) pos risk ((← loadU64 ctx 80) != 0)
  storeU64 ctx 80 (if seen then 1 else 0)
  if i > 0 then
    if (← loadU32 (pos-96) 0) >= (← loadU32 pos 0) then storeU64 ctx 16 1

@[noinline] def group (ctx ma count i : Ptr) : SolanaM Unit := do
  if count <= i then return ()
  visit ctx ma i
  if count <= i+1 then return ()
  visit ctx ma (i+1)
  if count <= i+2 then return ()
  visit ctx ma (i+2)
  if count <= i+3 then return ()
  visit ctx ma (i+3)

/-- Cross caller already checked count <= 16 when selecting the order slot. -/
@[noinline] def cross (domain pid first n clock ma total : Ptr) : SolanaM Bool := do
  CancelKeeperRow.session ma
  let ctx ← stackAlloc 256
  PlacementMarkets.setup ctx domain pid first n clock
  let count := (← loadU32 ma 150).toUInt64
  let cash ← loadU64 ma 83
  storeU64 ctx 80 0
  CancelKeeperTotals.start (ctx+160) cash
  group ctx ma count 0
  group ctx ma count 4
  group ctx ma count 8
  group ctx ma count 12
  CancelKeeperRow.assess (ctx+160) cash total ((← loadU64 ctx 16) == 0) ((← loadU64 ctx 80) != 0)
  return PlacementExtras.complete n (← loadU64 ctx 32)

/-- The isolated check uses only this subaccount's whole cash and slot.
Keep the membership scratch, page cursor and account mask separate. -/
@[noinline] def isolated (ctx ip total : Ptr) : SolanaM Unit := do
  let cash ← loadU64 ip 45
  let p ← stackAlloc 96
  CancelKeeperTotals.start p cash
  let risk ← Collect.snapshot ctx (ip+53)
  let seen ← CancelKeeperRow.add p (ip+53) risk false
  CancelKeeperRow.assess p cash total true seen

end Program.CancelKeeperWalk
