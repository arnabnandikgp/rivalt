import Owner

namespace Program.CancelClock
open LeanSVM

/-- Read the clock exactly once after order authentication. Return the
address of the 40-byte record for slot and signed timestamp consumers. -/
@[inline] def read : SolanaM Ptr := do
  let clock ← stackAlloc 40
  Owner.check ((← getClock clock) == 0)
  return clock

end Program.CancelClock
