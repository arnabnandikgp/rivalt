import PlacementSiblingImage

namespace Program.PlacementSiblingPage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankInput (rows slots)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail)
open PlacementRequestTerms (Valid)
open PlacementPackedTrailer (ident rev)
open PlacementPostingSlot (number opening)
open PlacementPostingPrice (fee Amounts)
open PlacementOutputResult (Output)
open PlacementOutputLayout (page)
open PlacementOutputSaved (image)
open PlacementDestination (row)
open PlaceBinding (generation)
open OrderRights (Claim reserved)
open OrderRule (Active)
open PackedRule (offset claim claims explains)
variable {s w : SvmState} {p len height mask i retained cost total : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {ip src dst : Raw} {msg : Bytes} {book : PlacementBank.Rows} {j : Nat}

open PlacementSiblingBasis (index prior posted)
variable {pre post extra : List Claim}

open PlacementSiblingRow (bytes count decoded)
open PlacementOutputLayout (layout)
open PlacementDepartureSpan (span selected)
open AccountView (dataPtr)
open PlacementTickPass (position)
open MakerInitRule (part)

theorem rowBytes (im : BytesAt s p src.data) (size : src.data.length = 6349) (lo : j < 16) :
    BytesAt s (p+UInt64.ofNat (offset j)) (bytes src j) ∧ (bytes src j).length = 390 := by
  have fit : offset j+390 ≤ src.data.length := by unfold offset;omega
  exact ⟨FundChunk.part im _ _ fit,by rw [PlacementSiblingRow.bytes,part,List.length_take,List.length_drop];omega⟩

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (out : Output s w p len xs e ip mask i retained cost total)
include h ready tail

theorem read (w : SvmState) :
    BytesAt w (page p len xs) (rows w p xs).order.data ∧ (rows w p xs).order.data.length = 6349 := by
  have size : (BankTable.descriptor xs 9).dataLen.toNat = 6349 := by
    rw [← BankTable.size (s:=s) (p:=p)]
    exact ready.2.2.2.2.2
  have cap := (layout h ready tail).msg
  have endAt := (OwnerPair.message p xs).toNat_lt
  have fit : (page p len xs).toNat+(BankTable.descriptor xs 9).dataLen.toNat ≤ 2^64 := by omega
  exact ⟨BankWire.image fit,(BankTable.size (s:=w) (p:=p)).trans size⟩

include out

theorem bits (lt : j < 16) :
    (Active (rows w p xs).order).testBit j =
      if index (BankWire.message s p xs len) = j then true
      else (Active (rows s p xs).order).testBit j := by
  obtain ⟨im,size⟩ := read h ready tail w
  obtain ⟨n,atMask,eq⟩ := out.bits
  have a := FundChunk.part im 107 2 (by omega)
  have same : part (rows w p xs).order.data 107 2 = encode 2 n.toNat :=
    AccountImage.unique (by rw [part,List.length_take,List.length_drop,width];omega) a.data atMask.data
  have value : Active (rows w p xs).order = n.toNat :=
    (congrArg Wire.decode same).trans (Wire.roundTrip _ _ n.toNat_lt)
  rw [value,PlacementSiblingBasis.mod]
  exact eq j lt

theorem selectedClaim :
    claim (rows w p xs).order (index (BankWire.message s p xs len)) =
      posted (BankWire.message s p xs len) cost := by
  have ok := out.checks.2.2.2.2.1
  obtain ⟨im,size⟩ := read h ready tail w
  obtain ⟨data,width⟩ :=
    rowBytes im size (PlacementSiblingBasis.bounded (BankWire.message s p xs len))
  have written := out.bytes
  rw [PlacementDestination.rowAt,PlacementDestination.start,← PlacementSiblingBasis.mod] at written
  obtain ⟨lenEq,cap,eq⟩ :=
    PlacementSiblingImage.stored ok.1 ok.2.2.2.2.2.2.1 (rows s p xs) cost
  have same := AccountImage.unique (width.trans lenEq.symm) data.data written.data
  rw [← PlacementSiblingRow.decode (by rw [same];exact cap),same,eq]

end Program.PlacementSiblingPage
