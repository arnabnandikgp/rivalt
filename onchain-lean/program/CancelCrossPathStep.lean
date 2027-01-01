import CancelCrossPathInput

namespace Program.CancelCrossPathStep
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

open CancelCrossPathInput (Input selected)
variable {next : Ptr → Ptr → Bool → Bool → SolanaM Unit} {check : Ptr → SolanaM Bool}
variable (h : Input s x m k r p q actor ma rec old)
include h

theorem enter (hit : selected ma rec old i) :
    route corrected x m k r p q height now next s =
      next (slot m i) (word ma 91) (due old 0 height.toNat now.toBitVec.toInt)
        (needs corrected ma actor old 0 height.toNat now.toBitVec.toInt) s := by
  obtain ⟨pos,aggregate,live⟩ := h.loaded hit
  rw [route,bind (CancelRightsTime.individual h.row h.length),bind pos,bind aggregate,
    bind live,bind (CancelRightsRead.branch h.signer h.margin (by rw [h.size];decide))]
  rfl

/-- Before invoking any continuation the cross path can reject the
membership link, a missing market, or a non-live order, in that order. -/
theorem missing (no : ¬∃ i, selected ma rec old i) :
    route corrected x m k r p q height now next s =
      .err (if Linked ma rec then
        if lookup ma (read old.data 148 4) = none then 6027 else 6025
        else 6023) s := by
  have width : 152 ≤ old.data.length := by rw [h.length];decide
  have fail (code : Ptr) := CancelSearchSlot.refused (code:=code) (t:=s) h.search h.row width
  rw [route,bind (CancelRightsTime.individual h.row h.length)]
  by_cases yes : Linked ma rec
  · rw [ite_eq_left yes]
    cases hit : lookup ma (read old.data 148 4) with
    | none =>
      rw [refused ((fail (code:=6027)).mpr ⟨.inr ⟨yes,hit,rfl⟩,rfl⟩)]
      rfl
    | some i =>
      have pos : CancelSearch.select m k r p s = .ok (slot m i) s := (CancelSearchSlot.selected h.search h.row width).mpr
        ⟨yes,⟨i,hit,rfl⟩,rfl⟩
      have total : loadU64 m 91 s = .ok (word ma 91) s := by
        rw [← (h.post hit).cross.aggregate];rfl
      have closed : ¬opened old (terms old) := fun live => no ⟨i,yes,hit,live⟩
      rw [bind pos,bind total,h.offset,refused (CancelFundsRead.inactive h.row h.tail closed)]
      rfl
  · rw [ite_eq_right yes,refused ((fail (code:=6023)).mpr ⟨.inl ⟨yes,rfl⟩,rfl⟩)]

end Program.CancelCrossPathStep
