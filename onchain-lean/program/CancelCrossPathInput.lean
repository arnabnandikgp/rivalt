import CancelCrossPath
import CancelCrossReleaseFrame
import CancelSearchSlot
import CancelRightsBranch

namespace Program.CancelCrossPathInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open PackedBytes (atOffset)
open IndividualRead (terms Codec)
open CancelCrossPath (route run)
open CancelSearchResult (Linked)
open CancelSearchRule (lookup)
open RestingBalance (opened)
open CancelRightsTime (due)
open CancelRightsBranch (needs)
open CollectSequence (bind refused)
variable {s t u : SvmState} {x m k r p q height now revision n code : Ptr}
    {ma rec old : Raw} {i : Nat} {corrected : Bool} {actor : Key}

/-- The margin mode and order address checks precede this step.
No slot is assumed to exist. No delegate grant or expiry is assumed. -/
structure Input (s : SvmState) (x m k r p q : Ptr) (actor : Key)
    (ma rec old : Raw) : Prop where
  signer : AccountImage.KeyAt s x actor
  margin : BytesAt s m ma.data
  address : AccountImage.KeyAt s k ma.account.key
  record : BytesAt s r rec.data
  size : ma.data.length = 1698
  width : rec.data.length = 124
  cap : PlaceIndex.count ma ≤ 16
  apart : m.toNat+1698 ≤ r.toNat
  row : BytesAt s p old.data
  length : old.data.length = 390
  codec : Codec old
  sep : r.toNat+124 ≤ p.toNat
  room : 232 ≤ s.stackSp.toNat
  above : s.stackSp.toNat ≤ m.toNat
  offset : q = atOffset p (terms old)

def selected (ma rec old : Raw) (i : Nat) :=
  Linked ma rec ∧ lookup ma (read old.data 148 4) = some i ∧ opened old (terms old)

variable (h : Input s x m k r p q actor ma rec old)
include h

theorem Input.search : CancelSearchResult.Input s m k r ma rec :=
  ⟨h.margin,h.address,h.record,by rw [h.size];decide,by rw [h.width];decide,h.cap⟩

theorem Input.post (hit : lookup ma (read old.data 148 4) = some i) :
    CancelCrossPostInput.Input s m r i ma rec p q old :=
  ⟨⟨h.margin,h.record,h.size,h.width,(CancelSearchRule.found hit).1,h.cap,h.apart⟩,
    h.row,h.length,h.codec,h.sep,h.room,h.above,h.offset⟩

theorem Input.tail : terms old+57 ≤ old.data.length := by
  rw [h.length];exact IndividualRead.room h.codec

theorem Input.loaded (hit : selected ma rec old i) :
    CancelSearch.select m k r p s = .ok (slot m i) s ∧
    loadU64 m 91 s = .ok (word ma 91) s ∧ CancelFunds.active q s = .ok () s := by
  refine ⟨(CancelSearchSlot.selected h.search h.row (by rw [h.length];decide)).mpr
    ⟨hit.1,⟨i,hit.2.1,rfl⟩,rfl⟩,?_,?_⟩
  · rw [← (h.post hit.2.1).cross.aggregate];rfl
  · rw [h.offset]
    exact (CancelFundsRead.live h.row h.tail).mpr ⟨hit.2.2,rfl⟩

end Program.CancelCrossPathInput
