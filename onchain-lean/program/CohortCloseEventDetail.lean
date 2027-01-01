import CohortCloseEventInput

namespace Program.CohortCloseEventDetail
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open FundBuffer (Prefix)
open Governance (field)
open CollectSequence (bind)
open SweepFeesBuffer (octet)
variable {s t u : SvmState} {p q : Ptr} {xs : Bytes}
open CohortCloseEventInput

variable {body : Bytes} {i : Nat}

theorem lengths (xs : Bytes) : 1 ≤ size xs ∧ size xs ≤ 75 := by
  unfold size
  split <;> decide

theorem flag (src : Contribution s q xs) :
    (s.readU8 (q+0) == 1) = present xs := by
  have h : s.readU8 (q+0) = PlaceShape.bit xs 0 :=
    PlaceShape.byteAt src.data.image 0 (Nat.le_trans (lengths xs).1 src.room)
  rw [h,present]

theorem later (src : Contribution s q xs) (h : Prefix 256 s t p body i) :
    (t.readU8 (q+0) == 1) = present xs := by
  have same : t.readU8 (q+0) = PlaceShape.bit xs 0 :=
    PlaceShape.byteAt (preserve h src.data) 0 (Nat.le_trans (lengths xs).1 src.room)
  rw [same,present]

theorem zero (h : Prefix 256 s t p body i) (room : i ≤ 162) :
    ∃ u, storeU8 (p+16+UInt64.ofNat i) 0 0 t = .ok () u ∧
      Prefix 256 s u p (body++[0]) (i+1) := by
  obtain ⟨u,op,out⟩ := octet h 0 (by omega)
  refine ⟨u,?_,out⟩
  unfold storeU8 at op ⊢
  rw [UInt64.add_zero]
  exact op

theorem prior (src : Contribution s q xs) (h : Prefix 256 s t p body 87) :
    ∃ u, CohortCloseEmit.detail (p+16+87) q t = .ok () u ∧
      Prefix 256 s u p (body++detail xs) (87+size xs) := by
  have cap := src.room
  simp only [CohortCloseEmit.detail,bind (RouteRule.byteLoad t q 0),later src h,detail,size]
  by_cases on : present xs = true
  · rw [size,ite_eq_left on] at cap
    obtain ⟨u,op,out⟩ := h.field src.data 0 75 cap
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at op
    simp only [on,ite_true]
    exact ⟨u,op,out⟩
  · simp only [ite_eq_right on]
    exact zero h (by decide)

end Program.CohortCloseEventDetail
