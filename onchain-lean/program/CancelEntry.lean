import CancelGate
import CancelShapeWire
import CancelWitness
import CancelClock
import CancelPackedLookup
import CancelIsolatedPath
import CancelCrossPath

namespace Program.CancelEntry
open LeanSVM

open AccountView (dataPtr keyPtr)

/-- The index search returns a computed account address. Check the
96-byte span before using it as a store destination. -/
@[inline] def cross (corrected : Bool) (actor m k r row tail slot now revision n : Ptr)
    (check : Ptr → SolanaM Bool) : SolanaM Unit := do
  let expired ← CancelRights.expired row slot now
  let found ← CancelSearch.select m k r row
  let total ← loadU64 m 91
  CancelFunds.active tail
  let needs ← CancelRights.keeper corrected actor m now expired
  let pos ← inputAddr found 96
  let done ← if needs then check total else pure (n == 0)
  CancelCrossRelease.commit m r pos row tail revision total expired done

@[noinline] def identify (packed : Bool) (ix order : Ptr) : SolanaM Ptr :=
  if packed then loadU64 ix 16 else loadU64 (dataPtr order) 42

@[noinline] def locate (packed : Bool) (order market ma rec pid ix : Ptr) : SolanaM Ptr :=
  if packed then CancelPackedLookup.read order market ma rec pid ix
  else CancelLookup.read order market ma rec pid

/-- One comparison program per authority policy. Invocation height is
supplied externally, subject to the same limitation as placement (F074).
On success every remaining index must be consumed by a real lookup. -/
@[inline] def request (corrected : Bool)
    (actor domain market layout ma rec order ix len pid count height : Ptr) : SolanaM Unit := do
  let packed ← CancelShape.decode ix len
  CancelGate.fixed actor domain market layout ma rec order pid
  let _ ← CancelWitness.access height count (dataPtr ma) order packed
  let address ← locate packed order market ma rec pid ix
  let tail ← inputAddr address 57
  let clock ← CancelClock.read
  let slot ← loadU64 clock 0
  let now ← loadU64 clock 32
  let revision ← loadU64 ix 8
  let id ← identify packed ix order
  let first ← AccountView.nextCursor order
  let row := if packed then CancelPick.row (dataPtr order) id else dataPtr order
  let n := count-7
  let m := dataPtr ma
  let r := dataPtr rec
  if (← loadU8 m 78) == 0 then
    CancelIsolatedPath.run corrected packed (keyPtr actor) domain (dataPtr market) (dataPtr layout)
      m (keyPtr ma) r (dataPtr order) row tail id revision clock slot now first n pid
  else
    cross corrected (keyPtr actor) m (keyPtr ma) r row tail slot now revision n
      (CancelKeeperWalk.cross domain pid first n clock m)

@[inline] def run (corrected : Bool) (input height : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  SolanaM.require (count >= 7) Err.notEnoughAccountKeys
  let (actor,domain,market,layout,ma,rec,order,ix,pid) ← Input.parse7 input
  request corrected actor domain market layout ma rec order ix.ptr ix.len pid count height

def entry (input : Ptr) : SolanaM Unit := run false input 1

def corrected (input : Ptr) : SolanaM Unit := run true input 1

end Program.CancelEntry
