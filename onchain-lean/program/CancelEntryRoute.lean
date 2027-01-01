import CancelEntry
import CancelEntryDispatch
import CancelEntryBounds

namespace Program.CancelEntryRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows headers)
open BankReleaseTail (Fresh flag)
open CancelWitnessTail (Clean)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height tail code : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed corrected : Bool}
open CancelClockLookup (lookup number addr order)
open CancelEntryDispatch (markers start)
open CancelIsolatedIndex (count)
open CancelClockService (slot now)
open MakerClock (ptr stamp)

def finish (corrected packed : Bool) (p len : Ptr) (xs : List SerializedAccSpec)
    (row tail id revision clock slot now first : Ptr) : SolanaM Unit := do
  let a := slots p xs len
  let m := dataPtr a.ma
  let r := dataPtr a.exec
  if (← loadU8 m 78) == 0 then
    CancelIsolatedPath.run corrected packed (keyPtr a.actor) a.dom (dataPtr a.market)
      (dataPtr a.layout) m (keyPtr a.ma) r (dataPtr a.order) row tail id revision
      clock slot now first (count xs) a.pid
  else
    CancelEntry.cross corrected (keyPtr a.actor) m (keyPtr a.ma) r row tail slot now
      revision (count xs) (CancelKeeperWalk.cross a.dom a.pid first (count xs) clock m)

def afterGate (corrected packed : Bool) (p len : Ptr) (xs : List SerializedAccSpec) :
    SolanaM Unit := do
  let address ← lookup p len xs packed
  let tail ← inputAddr address 57
  let clock ← CancelClock.read
  let slot ← loadU64 clock 0
  let now ← loadU64 clock 32
  let revision ← loadU64 (OwnerPair.message p xs) 8
  let id ← CancelClockRoute.readId p xs packed
  let first ← AccountView.nextCursor (accPtr p xs 6)
  finish corrected packed p len xs (addr p xs packed id) tail id revision clock slot now first

def direct (corrected packed : Bool) (p len tail : Ptr) (xs : List SerializedAccSpec)
    (s u : SvmState) :=
  let id := number s p len xs packed
  finish corrected packed p len xs (addr p xs packed id) tail id
    (CancelShape.revision (BankWire.message s p xs len)) (ptr u) (slot u) (now u)
    (accPtr p xs 7) (stamp u)

theorem handoff (got : CancelClockResult.Handoff s t u p len height tail xs e packed)
    (op : lookup p len xs packed t = .ok tail u) :
    afterGate corrected packed p len xs t = direct corrected packed p len tail xs s u := by
  have selected : CancelClockRoute.readId p xs packed (stamp u) =
      .ok (number s p len xs packed) (stamp u) := by
    cases packed
    · exact got.stored
    · exact got.signed rfl
  have rd := got.lookup.clock
  rw [afterGate,bind op,bind (CancelEntryBounds.balance got),bind rd.ok,bind rd.slotWord,
    bind rd.timeWord,bind got.bank.revision,bind selected,bind got.bank.cursor]
  rfl

end Program.CancelEntryRoute
