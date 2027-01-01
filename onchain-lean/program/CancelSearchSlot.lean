import CancelSearchResult

namespace Program.CancelSearchSlot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceIndex (market count start)
open CancelSearchRule (lookup Ordered)
open CancelSearchResult (outcome Linked Input)
open PlacementMarketMove (slot)
variable {s t : SvmState} {p k r o out code : Ptr} {ma rec row : Raw}
    {id : Nat} {output : Nat → Ptr}

theorem success : outcome s ma rec id output = .ok out t ↔
    Linked ma rec ∧ (∃ j, lookup ma id = some j ∧ out = output j) ∧ t = s := by
  by_cases yes : Linked ma rec
  · rw [outcome,ite_eq_left yes]
    cases lookup ma id <;> simp [Linked,yes.1,yes.2,eq_comm]
  · simp [outcome,yes]

theorem failure : outcome s ma rec id output = .err code t ↔
    ((¬Linked ma rec ∧ code = 6023) ∨
      (Linked ma rec ∧ lookup ma id = none ∧ code = 6027)) ∧ t = s := by
  by_cases yes : Linked ma rec
  · rw [outcome,ite_eq_left yes]
    cases lookup ma id <;> simp [Linked,yes.1,yes.2,eq_comm]
  · simp [outcome,yes,eq_comm]

theorem address (p : Ptr) (j : Nat) : slot p j = p+UInt64.ofNat (start j) := by
  rw [slot,PlacementInsert.ptr,start,UInt64.ofNat_add,UInt64.ofNat_mul,UInt64.add_assoc]
  rfl

variable (h : Input s p k r ma rec)
include h

theorem indexed (wanted : UInt32) :
    CancelSearch.index p k r wanted s = .ok out t ↔
      Linked ma rec ∧ lookup ma wanted.toNat = some out.toNat ∧ t = s := by
  rw [CancelSearchResult.index h,success]
  constructor
  · rintro ⟨linked,⟨j,hit,rfl⟩,same⟩
    have lt := (CancelSearchRule.found hit).1
    have cap := h.cap
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    exact ⟨linked,hit,same⟩
  · rintro ⟨linked,hit,same⟩
    exact ⟨linked,⟨_,hit,UInt64.ofNat_toNat.symm⟩,same⟩

variable (im : BytesAt s o row.data) (len : 152 ≤ row.data.length)
include im len

theorem selected : CancelSearch.select p k r o s = .ok out t ↔
    Linked ma rec ∧ (∃ j, lookup ma (read row.data 148 4) = some j ∧ out = slot p j) ∧ t = s := by
  rw [CancelSearchResult.select h im len,success]

theorem refused : CancelSearch.select p k r o s = .err code t ↔
    ((¬Linked ma rec ∧ code = 6023) ∨
      (Linked ma rec ∧ lookup ma (read row.data 148 4) = none ∧ code = 6027)) ∧ t = s := by
  rw [CancelSearchResult.select h im len,failure]

theorem ordered (sorted : Ordered ma) :
    CancelSearch.select p k r o s = .ok out t ↔
      Linked ma rec ∧
      (∃ j, j < count ma ∧ market ma j = read row.data 148 4 ∧ out = slot p j) ∧ t = s := by
  simp only [selected h im len,CancelSearchRule.ordered sorted,and_assoc]

theorem absent (sorted : Ordered ma) :
    CancelSearch.select p k r o s = .err 6027 t ↔
      Linked ma rec ∧ (∀ j, j < count ma → market ma j ≠ read row.data 148 4) ∧ t = s := by
  simp [refused h im len,CancelSearchRule.missing sorted,and_assoc]

/-- Even without sortedness, success exposes precisely the selected
96-byte slot and the margin's aggregate reservation in the same state. -/
theorem readback (ok : CancelSearch.select p k r o s = .ok out t) :
    Linked ma rec ∧ t = s ∧ loadU64 p 91 t = .ok (word ma 91) t ∧
    ∃ j, lookup ma (read row.data 148 4) = some j ∧ j < count ma ∧
      market ma j = read row.data 148 4 ∧ out = slot p j ∧ out.toNat = p.toNat+start j ∧
      BytesAt t out ((ma.data.drop (start j)).take 96) := by
  obtain ⟨linked,⟨j,found,rfl⟩,same⟩ := (selected h im len).mp ok
  subst t
  obtain ⟨small,eq⟩ := CancelSearchRule.found found
  have width := h.wide
  have cap := h.cap
  have endAt : start j + 96 ≤ ma.data.length := by unfold start;omega
  have total : s.readU64 (p+91) = word ma 91 := OwnerRead.wordAt h.margin 91 (by omega)
  refine ⟨linked,rfl,?_,j,found,small,eq,rfl,?_,?_⟩
  · rw [← total];rfl
  · rw [address,u64_add_ofNat_toNat_noWrap (by have := h.margin.fits;omega)]
  · rw [address]
    exact FundChunk.part h.margin _ 96 endAt

end Program.CancelSearchSlot
