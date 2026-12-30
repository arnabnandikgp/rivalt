import TradeSnapshot

/-! An individual order occupies exactly 390 bytes. Its own ID, stored
at offset 42, selects the canonical address. The caller supplies the
result of the address service for that ID and the margin key. -/
namespace Program.Individual
open LeanSVM

@[noinline] def fields (row : Ptr) : SolanaM Ptr := do
  SolanaM.require ((← loadU64 row 0) == 0x68becf5a2b41977d) 6004
  SolanaM.require ((← loadU8 row 152) <= 1 && (← loadU8 row 153) <= 1 &&
    (← loadU8 row 154) <= 1 && (← loadU8 row 155) <= 1) 6004
  let n ← loadU32 row 197
  SolanaM.require (n <= 3) 6004
  return row + 201 + n.toUInt64*44

@[noinline] def load (row margin account derived : Ptr) (bump : UInt8) : SolanaM Ptr := do
  let tail ← fields row
  requireKeyEq (row+10) margin 6025
  SolanaM.require ((← loadU8 row 8) == 7 && (← loadU8 row 9) == bump) 6025
  requireKeyEq account derived 6025
  return tail

/-- The initial prepared row has no financial or market binding yet. -/
@[noinline] def prior (row tail record market revision : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 tail 8) == revision) 6025
  if (← loadU8 tail 56) == 0 then pure ()
  else
    requireKeyEq (row+50) (record+10) 6025
    SolanaM.require ((← loadU32 row 148) == (← loadU32 market 42)) 6025

@[noinline] def available (tail revision gen reserved : Ptr) : SolanaM Ptr := do
  if (← loadU8 tail 56) == 0 then return reserved
  else PlaceReplace.available tail revision gen reserved

end Program.Individual
