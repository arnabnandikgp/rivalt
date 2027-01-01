import CancelSlot
import CancelSequence

/-! The caller supplies the authenticated slot in the cross margin.
Closing an order cannot change the market or remove the selected slot.
The checked release supplies the new aggregate before this suffix. -/
namespace Program.CancelCross
open LeanSVM

@[noinline] def commit (m r slot held total : Ptr) (done : Bool) : SolanaM Unit := do
  CancelSlot.change slot held
  storeU64 m 91 total
  CancelSequence.advance m r done

end Program.CancelCross
