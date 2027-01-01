import Owner

/-! Final steps of cancellation reserve commitment. The execution
increment precedes the margin check. Neither cancellation form consumes
the order nonce. -/
namespace Program.CancelSequence
open LeanSVM

@[noinline] def advance (m r : Ptr) (done : Bool) : SolanaM Unit := do
  SolanaM.require done 6028
  Owner.bump r 108
  Owner.bump m 101

end Program.CancelSequence
