import CancelRenewSigned
import CancelPagePostRead
import CancelPosted

namespace Program.CancelSealOrder
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (dataPtr)
open CancelGateInput (rows)
open CancelEntryReached (Reached)
variable {s t u : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env}
variable {i : Ptr} {packed : Bool}
open CancelIsolatedBank (position)
open CancelEntryIsolated (expired)
open CancelClockLookup (number)
variable {post : SvmState}
open CancelClockLookup (order)
open IndividualRead (terms)
open PackedBytes (atOffset)
open CancelSoloLaunch (Ready)
open CancelFinishInput (row)
open CancelFinishRelease (rev)
open CancelCrossReleaseRule (debit)
variable {a : Ptr}
open CancelRenewPosted (Posted)
variable {y : SvmState}
open CancelFinishAmount (left)
open CancelRenewSigned (Store)
variable {id revision total : Ptr}

/-- The same final order operation applies whether the debit was
carried on the margin account or an isolated position. -/
def WrittenOrder (s t : SvmState) (a : Ptr) (order : Raw) (id revision total : Ptr)
    (expired packed : Bool) :=
  if packed then CancelPagePostResult.Posted s t a order id revision total expired
  else CancelPosted.Posted s t a order revision total expired false

def Output (s y post : SvmState) (p len i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) :=
  WrittenOrder y post (dataPtr (accPtr p xs 6)) (rows s p xs).order (number s p len xs packed)
    (rev s p len xs) (left (position s p xs i) (row s p len xs packed))
    (expired s p len xs e packed) packed

variable (got : Reached s t u p len height tail xs e packed)
include got

theorem length : (rows s p xs).order.data.length = if packed then 6349 else 390 := by
  cases packed
  · exact got.fixed.lookup.length
  · have ready : CancelPackedLookupDecision.Ready s t p xs len e := got.fixed.lookup.ready
    exact ready.prepared.2.1.2.2.2

theorem stored (im : BytesAt y (dataPtr (accPtr p xs 6)) (rows s p xs).order.data)
    (high : y.stackSp.toNat ≤ (dataPtr (accPtr p xs 6)).toNat)
    (room : 232 ≤ y.stackSp.toNat) (i : Ptr) :
    ∃ post, Store s y post p len tail i xs e packed ∧ Output s y post p len i xs e packed := by
  cases packed
  · have eq : tail = atOffset (dataPtr (accPtr p xs 6)) (terms (rows s p xs).order) :=
      got.fixed.lookup.offset
    unfold Store
    rw [eq]
    exact CancelPosted.write im (length got) got.fixed.lookup.codec high room (rev s p len xs)
      (left (position s p xs i) (row s p len xs false)) (expired s p len xs e false) false
  · have ready : CancelPackedLookupDecision.Ready s t p xs len e := got.fixed.lookup.ready
    have eq : tail = CancelPagePostStore.tail (dataPtr (accPtr p xs 6))
        (rows s p xs).order (number s p len xs true) := got.fixed.lookup.offset
    unfold Store
    rw [eq]
    have loaded := CancelPickResult.loaded im (length got) ready.selected
    exact CancelPagePostResult.write im (length got) loaded high room (rev s p len xs)
      (left (position s p xs i) (row s p len xs true)) (expired s p len xs e true)

end Program.CancelSealOrder
