import PlacementInsert

/-! Cross witnesses are consumed by their original account indices.
The context accumulates margin and debit for siblings only. -/
namespace Program.PlacementMarkets
open LeanSVM

@[noinline] def setup (ctx domain pid first count clock : Ptr) : SolanaM Unit := do
  storeU64 ctx 0 pid
  storeU64 ctx 8 domain
  storeU64 ctx 16 0
  storeU64 ctx 24 count
  storeU64 ctx 32 0
  storeU64 ctx 40 (← loadU64 clock 0)
  storeU64 ctx 72 (← loadU64 clock 32)
  storeU64 ctx 152 first

@[noinline] def clear (slot : Ptr) : SolanaM Bool := do
  return (← loadU64 slot 4) == 0 && (← Wide.zero (slot+12)) && (← Wide.zero (slot+28)) &&
    (← Wide.zero (slot+44)) && (← Wide.zero (slot+60)) &&
    (← loadU64 slot 84) == 0 && (← loadU32 slot 92) == 0

@[noinline] def visit (ctx ma target i : Ptr) : SolanaM Unit := do
  let slot ← inputAddr (PlacementInsert.ptr ma i) 96
  if i > 0 then SolanaM.require ((← loadU32 (slot-96) 0) < (← loadU32 slot 0)) 6012
  let snapshot ← if target != i then Collect.snapshot ctx slot else pure 0
  let q ← loadU64 slot 4
  Collect.position slot (PlacementPortfolio.size q) (PlacementDraft.short q)
  if target != i then
    PlacementPortfolio.sibling (ctx+160) slot snapshot
    if (← loadU8 snapshot 213) != 0 then
      if !(← clear slot) then storeU64 ctx 16 1

@[noinline] def group (ctx ma target count i : Ptr) : SolanaM Unit := do
  if count <= i then return ()
  visit ctx ma target i
  if count <= i+1 then return ()
  visit ctx ma target (i+1)
  if count <= i+2 then return ()
  visit ctx ma target (i+2)
  if count <= i+3 then return ()
  visit ctx ma target (i+3)

@[noinline] def prepare (ctx ma margin record listing : Ptr) : SolanaM Ptr := do
  requireKeyEq (record+10) margin 6027
  SolanaM.require ((← loadU8 record 81) == 0 && (← loadU8 listing 46) == 1) 6027
  let count := (← loadU32 ma 150).toUInt64
  SolanaM.require (count <= 16) 6027
  let market ← loadU32 listing 42
  let target ← PlacePosition.find ma market.toUInt64 count
  PlacementTotals.start (ctx+160)
  group ctx ma target count 0
  group ctx ma target count 4
  group ctx ma target count 8
  group ctx ma target count 12
  let i ← if target == 16 then PlacementInsert.insert ma market else pure target
  storeU64 ctx 80 i
  loadU64 (PlacementInsert.ptr ma i) 76

@[noinline] def price (ctx slot ix snapshot cash prior : Ptr) : SolanaM Ptr := do
  let p ← stackAlloc 96
  let fee ← loadU64 ix 84
  let lots ← loadU64 ix 68
  let limit ← loadU64 ix 11
  let buy := (← loadU8 ix 67) == 1
  let reduce := (← loadU8 ix 10) == 1
  let restricted := (← loadU8 snapshot 213) != 0 || (← loadU64 ctx 16) != 0
  PlacementGate.check slot cash 0 prior lots limit (← loadU64 ix 108) buy reduce
  PlacementDraft.check p slot snapshot lots limit buy
  PlacementPortfolio.quote (ctx+160) slot snapshot cash 0 prior fee lots limit buy restricted reduce

end Program.PlacementMarkets
