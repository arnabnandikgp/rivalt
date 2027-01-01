import CancelCross
import CancelSave

namespace Program.CancelCrossPost
open LeanSVM

/-- Cross mode updates the selected reservation and both sequence
numbers before terminating the individual order and emitting its event. -/
@[noinline] def write (m r slot row tail revision held total : Ptr)
    (expired done : Bool) : SolanaM Unit := do
  CancelCross.commit m r slot held total done
  CancelSave.signal row tail revision total expired false

end Program.CancelCrossPost
