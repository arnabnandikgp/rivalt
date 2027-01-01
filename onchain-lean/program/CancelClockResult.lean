import CancelClockLookup
import CancelRightsTime

namespace Program.CancelClockResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open MakerClock (ptr start stamp)
open CollectSequence (bind refused)
variable {s t u v w : SvmState} {p len height tail out : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed : Bool} {used : Nat}

open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows)
open CancelClockService (slot now Read)
open PackedBytes (atOffset)
open IndividualRead (terms Codec)
open CancelIsolatedIndex (count)

open CancelClockLookup (depth lookup number addr order Accepted)

/-- Exact rows, clock and signed instruction at the exit from the
lookup and time stage. Expiry is evaluated on the selected row only. -/
structure Handoff (s t u : SvmState) (p len height tail : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) : Prop where
  bank : CancelClockBank.Fixed s (stamp u) p len height xs e packed (depth packed+40)
  lookup : Accepted s t u p len tail xs e packed
  stored : let id := number s p len xs packed
           loadU64 (addr p xs packed id) 42 (stamp u) = .ok id (stamp u)
  signed : packed = true → loadU64 (OwnerPair.message p xs) 16 (stamp u) =
    .ok (number s p len xs packed) (stamp u)
  slotValue : (slot u).toNat = e.clock.slot
  timeValue : (now u).toBitVec.toInt = e.clock.time
  due : let id := number s p len xs packed
        CancelRights.expired (addr p xs packed id) (slot u) (now u) (stamp u) =
          .ok (CancelRightsTime.due (order s p xs packed id) 0 e.clock.slot e.clock.time) (stamp u)
  margin : AccountImage.KeyAt (stamp u) (addr p xs packed (number s p len xs packed)+10)
    (rows s p xs).ma.account.key
  financial : AccountImage.KeyAt (stamp u) (addr p xs packed (number s p len xs packed)+50)
    (key (rows s p xs).exec 10)
  market : ((stamp u).readU32 (addr p xs packed (number s p len xs packed)+148)).toNat =
    Wire.read (rows s p xs).market.data 42 4

theorem read (h : CancelGateRaw.Runtime s p xs len e)
    (gate : CancelDispatch.run p height s = .ok packed t)
    (clock : PlacementBankClock.Runtime s e)
    (op : lookup p len xs packed t = .ok tail u) : Handoff s t u p len height tail xs e packed := by
  have got := CancelClockLookup.accepted h gate clock op
  have fixed := CancelClockBank.fixed h gate got.clock.frame
  have slotEq : (slot u).toNat = e.clock.slot := got.clock.value.slot
  have timeEq : (now u).toBitVec.toInt = e.clock.time := got.clock.value.now
  have im := got.image
  have size := got.length
  refine ⟨fixed,got,?_,?_,slotEq,timeEq,?_,?_,?_,?_⟩
  · dsimp only
    rw [loadU64_ok_iff]
    exact ⟨((OwnerRead.wordAt im 42 (by omega)).trans got.stored).symm,rfl⟩
  · intro yes
    subst packed
    exact CancelShape.readId fixed.msg fixed.gate.1
  · have exp := CancelRightsTime.individual (slot:=slot u) (now:=now u) im size
    rw [slotEq,timeEq] at exp
    exact exp
  · rw [← got.margin]
    exact AccountImage.asKey im 10 (by omega)
  · rw [← got.linked.1]
    exact AccountImage.asKey im 50 (by omega)
  · exact (read32 im 148 (by omega)).trans got.linked.2

end Program.CancelClockResult
