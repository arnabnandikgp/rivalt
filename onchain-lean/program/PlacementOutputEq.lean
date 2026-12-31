import PlacementOutputBounds

namespace Program.PlacementOutputEq
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlacementOutputBounds (before clear location positions cleared reads)
open PlacementDestination (row bounded rowNat select)
open PlaceWritten (Sources)
variable {s u : SvmState} {p ix m r x : Ptr} {msg data : Bytes}
    {margin financial signer : Key} {packed : Bool}

theorem afterMark (id gen rev risk total : Ptr) (bump : UInt8)
    (step : before p id packed s = .ok () u) (input : BytesAt u ix msg)
    (size : 152 ≤ msg.length) (ok : PlaceTerms.Policy msg)
    (above : 0x400000000 ≤ (location p id packed).toNat)
    (afterRow : (location p id packed).toNat+390 ≤ ix.toNat) :
    PlacementOutput.write p ix m r x id gen rev risk total bump packed s =
    PlacementPosting.write p ix m r x id gen rev risk total bump packed s := by
  obtain ⟨t,erase,saved⟩ := cleared packed above afterRow input
  obtain ⟨ptr,small,tail⟩ := positions above afterRow ok u
  obtain ⟨len,qty,fee⟩ := reads input size
  obtain ⟨len',qty',fee'⟩ := reads saved size
  unfold before at step
  unfold clear at erase
  simp only [location,row] at ptr tail erase
  cases packed
  · cases step
    cases erase
    simp only [PlacementOutput.write,PlacementPosting.write,PlaceNotify.persist,
      PlaceRow.save,PlaceStore.place,Bool.false_eq_true,ite_false,GovernRole.assoc] at ptr tail ⊢
    rw [bind ptr,bind len,bind small,bind tail,bind qty,bind fee,bind len,bind len,bind qty,bind fee]
  · simp only [ite_true] at ptr step erase tail
    simp only [PlacementOutput.write,PlacementPosting.write,PlaceNotify.persist,
      PlaceRow.save,PlaceStore.place,ite_true,GovernRole.assoc]
    rw [bind step,bind step,bind ptr,bind len,bind small,bind tail,bind qty,bind fee,
      bind erase,bind len,bind erase,bind len',bind qty',bind fee']

/-- The guards in the compiled writer are implied by source layout,
candidate policy and the size of the original order or page. -/
theorem same (src : Sources s p m (r+10) x ix margin financial signer msg)
    (dst : FundBuffer.Source s p data)
    (width : data.length = if packed then 6349 else 390)
    (afterDst : p.toNat+data.length ≤ ix.toNat)
    (above : 0x400000000 ≤ p.toNat)
    (fmt : PlaceShape.Format msg packed) (ok : PlaceTerms.Policy msg)
    (id gen rev risk total : Ptr) (bump : UInt8) :
    PlacementOutput.write p ix m r x id gen rev risk total bump packed s =
    PlacementPosting.write p ix m r x id gen rev risk total bump packed s := by
  cases packed
  · exact afterMark id gen rev risk total bump rfl src.message (PlaceShape.fits fmt)
      ok above src.after
  · have size : data.length = 6349 := width
    have bound : (id &&& 15).toNat < 16 := by rw [PlacementDestination.index];omega
    obtain ⟨t,n,op,changed,_⟩ := PlaceMask.mark dst.image (by omega) bound true
    have out := (select src dst size (by omega) id changed).1
    have pos := rowNat (p := p) (by have := ix.toNat_lt;omega) id
    exact afterMark id gen rev risk total bump op out.message (PlaceShape.fits fmt)
      ok (by change 0x400000000 ≤ (row p id).toNat;omega) out.after

end Program.PlacementOutputEq
