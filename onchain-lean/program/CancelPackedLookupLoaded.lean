import CancelPackedLookupPolicy
import CancelRightsTime

namespace Program.CancelPackedLookupLoaded
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open IndividualRead (Codec terms)
open PackedBytes (atOffset)
open AccountImage (KeyAt asKey asByte keyEq)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height q m r a out id : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {market ma rec page : Raw} {k : Key} {bump : UInt8}

open CancelLookupLink (Linked)
open CancelPickRule (Selected)

open CancelGateInput (slots rows)
open PlacementOrderAccount (Valid)
open PlacementBranchStart (buffer prepared)
open CancelPackedLookupHeader (Location Tagged Identity)
variable {used : Nat}

open CancelPackedLookupInput (first Prepared address tail record signed)

open CancelPackedLookupFind (answer derive finish call)

open CancelPackedLookupDecision (Ready)

open CancelPackedLookupPolicy (Agrees Accepted)
variable {rt : StartRule.Runtime}

/-- The terms pointer and every exposed field describe the same row of
the original page. Both words from the instruction remain readable. -/
structure Loaded (s u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (id : Ptr) : Prop where
  frame : Frame s u 584
  page : BytesAt u (dataPtr (accPtr p xs 6)) (rows s p xs).order.data
  width : (rows s p xs).order.data.length = 6349
  picked : CancelPickResult.Loaded u (dataPtr (accPtr p xs 6)) (rows s p xs).order id
  start : (address p xs id).toNat =
    (dataPtr (accPtr p xs 6)).toNat + PackedRule.offset (CancelPickRule.index id)
  stored : loadU64 (address p xs id) 42 u = .ok id u
  margin : KeyAt u (address p xs id+10) (rows s p xs).ma.account.key
  financial : KeyAt u (address p xs id+50) (key (rows s p xs).exec 10)
  market : (u.readU32 (address p xs id+148)).toNat = Wire.read (rows s p xs).market.data 42 4
  expirySlot : (u.readU64 (address p xs id+181)).toNat =
    Wire.read (record s p xs id).data 181 8
  expiryTime : (u.readU64 (address p xs id+189)).toBitVec.toInt =
    RiskWire.signed (record s p xs id).data 189 8
  revision : loadU64 (OwnerPair.message p xs) 8 u =
    .ok (CancelShape.revision (BankWire.message s p xs len)) u
  requested : loadU64 (OwnerPair.message p xs) 16 u = .ok id u

theorem loaded (h : CancelGateInput.Input s p xs len e)
    (fmt : CancelShape.Format (BankWire.message s p xs len) true)
    (valid : Ready s t p xs len e) (fr : Frame s u 584) :
    Loaded s u p len xs (signed s p len xs) := by
  let id := signed s p len xs
  have page := (CancelPackedLookupInput.image h fr valid.prepared.2.1).bytes
  have width : (rows s p xs).order.data.length = 6349 := valid.prepared.2.1.2.2.2
  have picked := CancelPickResult.loaded page width valid.selected
  have im : BytesAt u (address p xs id) (record s p xs id).data := picked.image
  have size : (record s p xs id).data.length = 390 := picked.size
  obtain ⟨high,msg,_⟩ := BankLayout.instruction h.wire h.low
  have later := OwnerScratch.keepInput msg high (below fr)
  refine ⟨fr,page,width,picked,?_,?_,?_,?_,?_,read64 im 181 (by omega),
    OwnerDelegate.signedRead (read64 im 189 (by omega)),
    CancelShape.readRevision later fmt,CancelShape.readId later fmt⟩
  · have fit := page.fits
    have limit := CancelPickRule.small (signed s p len xs)
    rw [address,CancelPick.row,PackedBytes.base,atOffset,u64_add_ofNat_toNat_noWrap
      (by unfold PackedRule.offset;unfold CancelPickRule.index at limit;omega)]
    rfl
  · rw [loadU64_ok_iff]
    exact ⟨((OwnerRead.wordAt im 42 (by omega)).trans picked.signed).symm,rfl⟩
  · rw [← valid.margin,← picked.margin]
    exact asKey im 10 (by omega)
  · rw [← valid.linked.1]
    exact asKey im 50 (by omega)
  · exact (read32 im 148 (by omega)).trans valid.linked.2

end Program.CancelPackedLookupLoaded
