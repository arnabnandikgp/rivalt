import CancelCrossPost
import CancelFunds

namespace Program.CancelCrossRelease
open LeanSVM

/-- Both booking writes take their amounts from the selected order's
checked subtraction. The caller reads the pre-release margin total. -/
@[noinline] def commit (m r slot row tail expected total : Ptr)
    (expired done : Bool) : SolanaM Unit := do
  let next ← CancelFunds.release tail expected total
  CancelCrossPost.write m r slot row tail expected (total-next) next expired done

end Program.CancelCrossRelease
