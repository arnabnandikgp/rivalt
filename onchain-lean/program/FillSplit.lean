import FillIntent

namespace Program.FillSplit
open LeanSVM

/-- The search and menu paths may use a split different from the
zero lots in their signed candidate rows. An explicit path may not.
No path may invent a leg beyond the signed candidate count. -/
@[noinline] def bound (ix n : Ptr) (explicit : Bool) (a b c : Ptr) : SolanaM Bool := do
  if n == 1 then
    let one ← FillCandidate.signed (ix+116) explicit a
    return one && b == 0 && c == 0
  if n == 2 then
    let one ← FillCandidate.signed (ix+116) explicit a
    let two ← FillCandidate.signed (ix+160) explicit b
    return one && two && c == 0
  if n == 3 then
    let one ← FillCandidate.signed (ix+116) explicit a
    let two ← FillCandidate.signed (ix+160) explicit b
    let three ← FillCandidate.signed (ix+204) explicit c
    return one && two && three
  return false

end Program.FillSplit
