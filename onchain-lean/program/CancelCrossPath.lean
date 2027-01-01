import CancelSearch
import CancelRights
import CancelCrossRelease

namespace Program.CancelCrossPath
open LeanSVM

/-- A direct or expired cancellation has no remaining-account work in
cross mode. A live order without direct authority requires the keeper
path. The continuation receives the slot pointer and the original total. -/
@[inline] def route (corrected : Bool) (actor m k r row tail height now : Ptr)
    (next : Ptr → Ptr → Bool → Bool → SolanaM Unit) : SolanaM Unit := do
  let expired ← CancelRights.expired row height now
  let pos ← CancelSearch.select m k r row
  let total ← loadU64 m 91
  CancelFunds.active tail
  let needs ← CancelRights.keeper corrected actor m now expired
  next pos total expired needs

/-- Cross mode uses no remaining accounts on the direct path. All
additional witnesses must be consumed during the keeper check, if any.
Coverage is checked by the booking code after the hold calculation. -/
@[inline] def run (corrected : Bool) (actor m k r row tail height now revision n : Ptr)
    (check : Ptr → SolanaM Bool) : SolanaM Unit :=
  route corrected actor m k r row tail height now fun pos total expired needs => do
    let done ← if needs then check total else pure (n == 0)
    CancelCrossRelease.commit m r pos row tail revision total expired done

end Program.CancelCrossPath
