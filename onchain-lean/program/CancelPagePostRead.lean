import CancelPagePostResult

namespace Program.CancelPagePostRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelPagePostImage (after closed Layout)
open CancelPagePostStore (maskedByte tail)
open CancelPagePostResult (Posted)
open CancelPick (row)
open CancelPickRule (index small)
open CancelPickRow (record)
open PackedBytes (atOffset)
open PackedRule (offset)
open OrderRule (Active)
variable {s t u v : SvmState} {p id revision total endAt : Ptr} {page : Raw} {expired : Bool}

/-- Lookup may precede the writes to other accounts. At persistence
the same packed page must still be present in memory. -/
theorem picked (initial : BytesAt u p page.data) (len : page.data.length = 6349)
    (pick : CancelPick.select p id u = .ok endAt v)
    (im : BytesAt s p page.data) (above : s.stackSp.toNat ≤ p.toNat)
    (room : 232 ≤ s.stackSp.toNat) (revision total : Ptr) (expired : Bool) :
    ∃ t, CancelPagePost.write p id endAt revision total expired s = .ok () t ∧
      Posted s t p page id revision total expired := by
  obtain ⟨hit,eq,_⟩ := (CancelPickResult.complete initial len).mp pick
  rw [eq]
  exact CancelPagePostResult.write im len (CancelPickResult.loaded im len hit)
    above room revision total expired

variable (h : Posted s t p page id revision total expired)
include h

theorem kept (z : Ptr) (hi : s.stackSp.toNat ≤ z.toNat) (mask : ¬inSpanNat (p+107) 2 z)
    (away : ¬inSpanNat (row p id) 390 z) : t.mem z = s.mem z := by
  have fit := h.image.fits
  rw [h.layout.length] at fit
  have addr : (p+107).toNat = p.toNat+107 := u64_add_ofNat_toNat_noWrap (k:=107) (by omega)
  have := small id
  rw [h.outside z hi away,maskedByte,ite_eq_right (by unfold inSpanNat at mask;omega)]

theorem cleared : (Active (after page id revision expired)).testBit (index id) = false := by
  rw [h.layout.bits _ (small id),ite_eq_left rfl]

theorem sibling {j : Nat} (lt : j < 16) (other : index id ≠ j) :
    (Active (after page id revision expired)).testBit j = (Active page).testBit j ∧
      BytesAt t (atOffset p (offset j)) (PlacementSiblingRow.bytes page j) := by
  refine ⟨by rw [h.layout.bits _ lt,ite_eq_right other],?_⟩
  rw [← h.layout.siblings _ lt other]
  exact FundChunk.part h.image _ 390 (by rw [h.layout.length];unfold offset;omega)

theorem claims (fit : ∀ j, j < 16 → index id ≠ j → (Active page).testBit j = true →
    PackedRule.candidates page j ≤ 3) :
    PlacementSiblingSplit.Same page (after page id revision expired) (index id) := by
  intro j lt other
  exact ⟨(sibling h lt other).1,fun live =>
    PlacementSiblingRow.unchanged (h.layout.siblings j lt other) (fit j lt other live)⟩

end Program.CancelPagePostRead
