import FillAmount
import FillCandidate

namespace Program.FillIntent
open LeanSVM

/-- The direct entry forms have the same RouteIntent prefix after the
selector. Only read the candidate count if the fixed fields fit. -/
@[noinline] def span (ix len : Ptr) : SolanaM Ptr := do
  SolanaM.require (116 <= len) Err.invalidInstructionData
  let side ← loadU8 ix 39
  let n ← loadU32 ix 112
  SolanaM.require (side <= 1 && 116+n.toUInt64*44 <= len) Err.invalidInstructionData
  return n.toUInt64

/-- Checked at the financial stage. The caller distinguishes the
preliminary order checks from quote unavailability. -/
@[noinline] def candidates (ix n : Ptr) (explicit : Bool) : SolanaM Unit := do
  RestingTerms.candidates (ix+116) n (← loadU64 ix 40) explicit

@[noinline] def priced (ix a b c x y z : Ptr) : SolanaM Bool := do
  let side ← loadU8 ix 39
  let q ← loadU64 ix 40
  let limit ← loadU64 ix 48
  let budget ← loadU64 ix 56
  return FillAmount.accepts (side == 1) q limit budget a b c x y z

end Program.FillIntent
