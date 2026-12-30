import RestingSignal

namespace Program.PlaceNotify
open LeanSVM

@[noinline] def persist (p ix margin financial signer id gen revision risk total : Ptr)
    (bump : UInt8) (packed : Bool) : SolanaM Unit := do
  let count := (← loadU32 ix 140).toUInt64
  PlaceRow.save p ix margin financial signer id gen revision risk bump packed
  RestingSignal.emit p (p+201+count*44) total

end Program.PlaceNotify
