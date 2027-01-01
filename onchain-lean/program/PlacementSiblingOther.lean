import PlacementSiblingPage

namespace Program.PlacementSiblingOther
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

open PlacementSiblingPage (rowBytes)
open PlacementSiblingSplit (Same)
variable {a : Ptr}

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (out : Output s w p len xs e ip mask i retained cost total)
include h ready tail
include out

theorem kept (lt : j < 16) (ne : index (BankWire.message s p xs len) ≠ j)
    (lo : (page p len xs).toNat+offset j ≤ a.toNat)
    (hi : a.toNat < (page p len xs).toNat+offset j+390) :
    w.mem a = s.mem a := by
  have lay := layout h ready tail
  have one := lay.actor
  have two := lay.actorEnd
  have three := lay.beforeRecord
  have four := lay.beforePage
  have five := lay.msg
  have low : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  have last := (OwnerPair.message p xs).toNat_lt
  have head : (page p len xs+107).toNat = (page p len xs).toNat+107 :=
    u64_add_ofNat_toNat_noWrap (k:=107) (by omega)
  have atRow := PlacementDestination.rowNat (p:=page p len xs) (by omega)
    (ident (BankWire.message s p xs len))
  rw [PlacementDestination.start,← PlacementSiblingBasis.mod] at atRow
  have chosen := out.checks.2.1
  have slot : (page p len xs).toNat+6349 ≤ (position p xs i).toNat :=
    (span h ready tail (selected chosen) (n:=157) chosen.2.2.2.2.2.1).order
  unfold offset at lo hi atRow
  refine out.kept a (by omega) ⟨.inr (by omega),.inr (by omega),by unfold inSpanNat;omega,
    by unfold inSpanNat;omega,.inl (by omega),?_⟩
  intro _ raw acc hit
  have tick : (page p len xs).toNat+6349 ≤ (dataPtr acc).toNat :=
    (span h ready tail hit.slot hit.width).order
  unfold inSpanNat
  omega

theorem other (lt : j < 16) (ne : index (BankWire.message s p xs len) ≠ j) :
    bytes (rows w p xs).order j = bytes (rows s p xs).order j := by
  obtain ⟨before,left⟩ := PlacementSiblingPage.read h ready tail s
  obtain ⟨after,right⟩ := PlacementSiblingPage.read h ready tail w
  obtain ⟨orig,width⟩ := rowBytes before left lt
  obtain ⟨final,size⟩ := rowBytes after right lt
  have fit := before.fits
  have ptr : (page p len xs+UInt64.ofNat (offset j)).toNat = (page p len xs).toNat+offset j :=
    u64_add_ofNat_toNat_noWrap (by unfold offset;omega)
  have preserve : BytesAt w (page p len xs+UInt64.ofNat (offset j)) (bytes (rows s p xs).order j) :=
    FundEvent.move orig (fun k ge bound => kept h ready tail out lt ne (by omega) (by omega))
  exact AccountImage.unique (size.trans width.symm) final.data preserve.data

theorem same (valid : ∀ k, k < 16 → (Active (rows s p xs).order).testBit k = true →
    PackedRule.candidates (rows s p xs).order k ≤ 3) :
    Same (rows s p xs).order (rows w p xs).order (index (BankWire.message s p xs len)) := by
  intro k lt ne
  rw [PlacementSiblingPage.bits h ready tail out lt,ite_eq_right ne]
  exact ⟨rfl,fun live => PlacementSiblingRow.unchanged (other h ready tail out lt ne) (valid k lt live)⟩

end Program.PlacementSiblingOther
