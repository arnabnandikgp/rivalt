import RestingCalc

namespace Program.CancelFunds
open LeanSVM

/-- The account loader already checked the version. Check liveness before
authorization. Hold arithmetic comes after any needed maintenance proof. -/
@[noinline] def active (tail : Ptr) : SolanaM Unit := do
  let placed ← loadU64 tail 16
  let initial ← loadU64 tail 24
  let left ← loadU64 tail 32
  let risk ← loadU64 tail 40
  let status ← loadU8 tail 56
  SolanaM.require (status == 1 && 0 < left && left <= placed && risk <= initial) 6025

/-- Cancellation consumes a revision. A fill also checks the position
generation. An old order can still be closed after a change of generation. -/
@[noinline] def release (tail expected total : Ptr) : SolanaM Ptr := do
  let revision ← loadU64 tail 8
  let risk ← loadU64 tail 40
  let fee ← loadU64 tail 48
  RestingCalc.release revision expected risk fee total

/-- Both encodings share this final 57-byte segment. Preserve generation
and placement basis. Keep the cancelled and expired states distinct. -/
@[noinline] def close (tail revision : Ptr) (expired : Bool) : SolanaM Unit := do
  storeU64 tail 8 (revision+1)
  storeU64 tail 32 0
  storeU64 tail 40 0
  storeU64 tail 48 0
  storeU8 tail 56 (if expired then 4 else 3)

end Program.CancelFunds
