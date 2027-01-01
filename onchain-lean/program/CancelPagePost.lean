import CancelMask
import CancelSave
import CancelPick

namespace Program.CancelPagePost
open LeanSVM

/-- The earlier lookup supplies the selected row's terms pointer.
Cancellation clears the live bit, persists the terminal row with zero
padding and emits the order event with the new aggregate reservation. -/
@[inline] def write (page id tail revision total : Ptr) (expired : Bool) : SolanaM Unit := do
  CancelMask.clear page (id%16)
  CancelSave.signal (CancelPick.row page id) tail revision total expired true

end Program.CancelPagePost
