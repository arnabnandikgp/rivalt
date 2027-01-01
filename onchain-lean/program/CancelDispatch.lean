import CancelGate
import CancelShapeWire

namespace Program.CancelDispatch
open LeanSVM

/-- The caller supplies the invocation height. This common front end
finishes before destination authentication, clock or witness reads. -/
@[inline] def request (actor domain market layout ma rec order ix len pid count height : Ptr) :
    SolanaM Bool := do
  let packed ← CancelShape.decode ix len
  CancelGate.check actor domain market layout ma rec order pid height count packed
  return packed

/-- Cancel only. The comparison entry rejects fewer than seven accounts
before reading a discriminator. After the prefix, the parser traverses
all remaining accounts to locate the full instruction and program ID. -/
@[noinline] def run (input height : Ptr) : SolanaM Bool := do
  let count ← Input.numAccounts input
  SolanaM.require (count >= 7) Err.notEnoughAccountKeys
  let (actor,domain,market,layout,ma,rec,order,ix,pid) ← Input.parse7 input
  request actor domain market layout ma rec order ix.ptr ix.len pid count height

end Program.CancelDispatch
