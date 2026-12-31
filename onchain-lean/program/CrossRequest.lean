import Individual

/-! Individual placement through the amount available for re-reservation.
Static account headers and the canonical address derivation are supplied
by the caller. This stage does not grant funded admission or write state. -/
namespace Program.CrossRequest
open LeanSVM

@[inline] def checkWith (ix len row maKey account derived signing listing actor ma rec risk
    slot now : Ptr) (bump : UInt8) (read : SolanaM Ptr) : SolanaM Ptr := do
  let endArgs ← PlaceWire.decode ix len false
  let revision ← loadU64 endArgs 0
  let tail ← Individual.load row maKey account derived bump
  Individual.prior row tail rec listing revision
  PlacePosition.check ix signing listing actor ma rec risk slot now false read
  let gen ← loadU64 ix 108
  let reserved ← loadU64 ma 91
  Individual.available tail revision gen reserved

@[inline] def check (ix len row maKey account derived signing listing actor ma rec risk st
    slot now : Ptr) (bump : UInt8) : SolanaM Ptr :=
  checkWith ix len row maKey account derived signing listing actor ma rec risk slot now bump (do
    TradeSnapshot.verify st risk slot now
    PlacePosition.cross maKey ma rec listing)

end Program.CrossRequest
