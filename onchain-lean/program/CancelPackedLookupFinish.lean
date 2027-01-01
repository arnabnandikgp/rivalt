import CancelPackedLookupFind

namespace Program.CancelPackedLookupFinish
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

/-- Destination binding and actual lookup with creation disabled.
The status and reservation checks remain after selection. -/
theorem checked (h : CancelGateInput.Input s p xs len e)
    (valid : Valid (rows s p xs).order e.runtime.clearing true)
    (frame : Frame s v used) (addr : KeyAt v a k) :
    let y := rows s p xs
    finish p xs a bump id v = .ok out u ↔
      Identity y.ma.account.key (key y.exec 10) y.order k bump ∧ Selected y.order id ∧
      Linked (record s p xs id) y.exec y.market ∧ out = tail s p xs id ∧ u = v := by
  have im := CancelGateInput.images h
  have page := CancelPackedLookupInput.image h frame valid
  have exec := (after im.exec frame).bytes
  have position : KeyAt v (dataPtr (accPtr p xs 5)+10) (key (rows s p xs).exec 10) :=
    asKey exec 10 (by rw [im.execSize];decide)
  have pre (endAt : SvmState) :=
    CancelPackedLookupHeader.identity (t:=endAt) (bump:=bump) page.bytes valid.2.2.2
      (keyAfter im.ma.info.address frame).bytes.data position page.info.address.bytes.data addr
  have post (hit : Selected (rows s p xs).order id) (endAt : SvmState) :=
    let picked := CancelPickResult.loaded page.bytes valid.2.2.2 hit
    CancelLookupLink.checked (t:=endAt) picked.image picked.size exec im.execSize
      (after im.market frame).bytes im.marketSize
  simp only [finish,bind_ok_iff,OwnerContext.one,pure_ok_iff]
  constructor
  · rintro ⟨z,check,q,w,selected,x,matchKey,eq,last⟩
    obtain ⟨who,same⟩ := (pre z).mp check
    subst z
    obtain ⟨hit,whereAt,same⟩ := (CancelPickResult.complete page.bytes valid.2.2.2).mp selected
    subst w
    obtain ⟨linked,matchEnd⟩ := (post hit x).mp matchKey
    exact ⟨who,hit,linked,eq.trans whereAt,last.trans matchEnd⟩
  · rintro ⟨who,hit,linked,eq,last⟩
    exact ⟨v,(pre v).mpr ⟨who,rfl⟩,_,v,
      (CancelPickResult.complete page.bytes valid.2.2.2).mpr ⟨hit,rfl,rfl⟩,
      v,(post hit v).mpr ⟨linked,rfl⟩,eq,last⟩

end Program.CancelPackedLookupFinish
