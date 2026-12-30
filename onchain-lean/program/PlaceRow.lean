import PlaceStore

namespace Program.PlaceRow
open LeanSVM

@[noinline] def save (p ix margin financial signer id gen revision risk : Ptr)
    (bump : UInt8) (packed : Bool) : SolanaM Unit := do
  if packed then memset p 0 390
  PlaceStore.place p ix margin financial signer id gen revision risk bump

@[noinline] def mark (page index : Ptr) (active : Bool) : SolanaM Unit := do
  let mask ← loadU16 page 107
  let bit := (1 : UInt64) <<< index
  let out := if active then mask.toUInt64 ||| bit else mask.toUInt64 &&& (0xffff ^^^ bit)
  storeU16 page 107 out.toUInt16

end Program.PlaceRow
