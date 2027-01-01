import RestingTerms

namespace Program.FillCandidate
open LeanSVM

/-- Check a signed candidate against a single authenticated offer.
An unused ordinary registration still binds the ID. Menu registration
epochs are bound before looking for a positive quantity. -/
@[noinline] def agrees (row : Ptr) (id : UInt32) (authority control shape depth : Ptr)
    (menu : Bool) (lots : Ptr) (live : Bool) : SolanaM Bool := do
  let who ← loadU32 row 0
  let a ← loadU64 row 4
  let b ← loadU64 row 12
  let c ← loadU64 row 20
  let d ← loadU64 row 28
  let current := a == authority && b == control && c == shape && d == depth
  return who == id && (lots == 0 || live) && ((!menu && lots == 0) || current)

/-- Explicit orders and maker unwinds bind the exact number of lots.
The other direct market entry forms bind a zero in this field. -/
@[inline] def signed (row : Ptr) (exact : Bool) (lots : Ptr) : SolanaM Bool := do
  return (← loadU64 row 36) == (if exact then lots else 0)

end Program.FillCandidate
