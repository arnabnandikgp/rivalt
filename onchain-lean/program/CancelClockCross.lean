import CancelClockResult
import CancelCrossPathInput

namespace Program.CancelClockCross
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

/-- Actual account pointers and images carried out of the individual
branch. The margin-mode decision remains with the caller. -/
def Input (s u : SvmState) (p tail : Ptr) (xs : List SerializedAccSpec) :=
  let y := rows s p xs
  CancelCrossPathInput.Input (stamp u) (keyPtr (accPtr p xs 0)) (dataPtr (accPtr p xs 4))
    (keyPtr (accPtr p xs 4)) (dataPtr (accPtr p xs 5)) (dataPtr (accPtr p xs 6)) tail
    y.actor.account.key y.ma y.exec y.order

def select (p : Ptr) (xs : List SerializedAccSpec) :=
  CancelSearch.select (dataPtr (accPtr p xs 4)) (keyPtr (accPtr p xs 4))
    (dataPtr (accPtr p xs 5)) (dataPtr (accPtr p xs 6))

theorem fromHandoff (got : CancelClockResult.Handoff s t u p len height tail xs e false)
    (room : 832 ≤ s.stackSp.toNat) (cap : PlaceIndex.count (rows s p xs).ma ≤ 16) :
    Input s u p tail xs := by
  have b := got.bank
  have row := got.lookup
  have level : (stamp u).stackSp.toNat+600 = s.stackSp.toNat := b.frame.level
  exact ⟨b.signer,b.margin,b.address,b.record,b.size,b.width,cap,b.apart,row.image,
    row.length,row.codec,b.sep,by omega,b.above,row.offset⟩

/-- The fixed gate does not validate the active slot count. A completed
search implies the capacity guard passed. A 6099 refusal on an oversized
image remains outside the parity statement. -/
theorem bounded (got : CancelClockResult.Handoff s t u p len height tail xs e false)
    (found : select p xs (stamp u) = .ok out v) : PlaceIndex.count (rows s p xs).ma ≤ 16 := by
  have b := got.bank
  have linked := FundReportInput.same
    (AccountImage.asKey b.record 10 (by rw [b.width];decide)) b.address
  rw [show UInt64.ofNat 10 = 10 by rfl] at linked
  rw [select,CancelSearch.select,bind (RouteRule.intLoad ..),bind_ok_iff] at found
  obtain ⟨_,_,hit,_⟩ := found
  rw [CancelSearch.index,bind linked,bind (RouteRule.byteLoad ..),bind_ok_iff,OwnerContext.one] at hit
  obtain ⟨_,check,rest⟩ := hit
  rw [require_ok_iff] at check
  rw [check.2,bind (RouteRule.intLoad ..),bind_ok_iff,OwnerContext.one] at rest
  obtain ⟨_,guard,_⟩ := rest
  rw [require_ok_iff,decide_eq_true_eq,UInt64.le_iff_toNat_le,UInt32.toNat_toUInt64] at guard
  have n : ((stamp u).readU32 (dataPtr (accPtr p xs 4)+150)).toNat =
      PlaceIndex.count (rows s p xs).ma := read32 b.margin 150 (by rw [b.size];decide)
  rw [n] at guard
  exact guard.1

variable (h : CancelGateRaw.Runtime s p xs len e)
    (gate : CancelDispatch.run p height s = .ok false t)
    (clock : PlacementBankClock.Runtime s e)
    (op : CancelLookupInput.run p len xs t = .ok tail u)
    (room : 832 ≤ s.stackSp.toNat)
include h gate clock op room

theorem input (cap : PlaceIndex.count (rows s p xs).ma ≤ 16) :
    Input s u p tail xs :=
  fromHandoff (CancelClockResult.read h gate clock op) room cap

theorem fromSelection (found : select p xs (stamp u) = .ok out v) :
    Input s u p tail xs := by
  have got := CancelClockResult.read h gate clock op
  exact fromHandoff got room (bounded got found)

end Program.CancelClockCross
