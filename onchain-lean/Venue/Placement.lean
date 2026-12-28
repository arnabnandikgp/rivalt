import Venue.SlotWire

/-! Identify the unique insertion index directly in the original slot
headers and read the same ordered prefix and suffix after a host commit. -/
namespace Venue.Placement
open Venue.Membership CashWire Wire RiskWire

structure Gap (xs : List Slot) (id i : Nat) : Prop where
  bound : i ≤ xs.length
  left : ∀ j (h : j < xs.length), j < i → xs[j].1 < id
  right : ∀ j (h : j < xs.length), i ≤ j → id < xs[j].1

theorem unique {xs : List Slot} {id i k : Nat} (a : Gap xs id i) (b : Gap xs id k) :
    i = k := by
  have le := a.bound
  have ge := b.bound
  by_cases lt : i < k
  · have x := a.right i (by omega) (Nat.le_refl _)
    have y := b.left i (by omega) lt
    omega
  by_cases gt : k < i
  · have x := b.right k (by omega) (Nat.le_refl _)
    have y := a.left k (by omega) gt
    omega
  omega

theorem locate (x : Slot) (xs : List Slot) (sorted : xs.Pairwise before)
    (unused : x.1 ∉ xs.map Prod.fst) :
    ∃ i, Gap xs x.1 i ∧ Venue.Membership.insert x xs = xs.take i ++ x :: xs.drop i := by
  induction xs with
  | nil =>
    refine ⟨0,⟨Nat.le_refl _,?_,?_⟩,rfl⟩ <;> intro j hj <;> simp at hj
  | cons a xs ih =>
    obtain ⟨earlier,tail⟩ := List.pairwise_cons.mp sorted
    simp only [List.map_cons,List.mem_cons,not_or] at unused
    rw [Venue.Membership.insert]
    split
    · rename_i lt
      refine ⟨0,⟨Nat.zero_le _,fun _ _ h => False.elim (Nat.not_lt_zero _ h),?_⟩,rfl⟩
      intro j h _
      cases j with
      | zero => exact lt
      | succ j =>
        rw [List.getElem_cons_succ]
        exact Nat.lt_trans lt (earlier _ (List.getElem_mem _))
    · rename_i ge
      obtain ⟨i,h,eq⟩ := ih tail unused.2
      refine ⟨i+1,⟨Nat.succ_le_succ h.bound,?_,?_⟩,by simp [eq]⟩
      · intro j hj less
        cases j with
        | zero =>
          change a.1 < x.1
          have := unused.1
          omega
        | succ j =>
          rw [List.getElem_cons_succ]
          exact h.left _ _ (Nat.lt_of_succ_lt_succ less)
      · intro j hj more
        cases j with
        | zero => omega
        | succ j =>
          rw [List.getElem_cons_succ]
          exact h.right _ _ (Nat.le_of_succ_le_succ more)

theorem original (m : Raw) (id : UInt32) (i : Nat) :
    Gap (slots m) id.toNat i ↔
      i ≤ read m.data 150 4 ∧
      (∀ j, j < read m.data 150 4 → j < i → (marketAt m j).toNat < id.toNat) ∧
      (∀ j, j < read m.data 150 4 → i ≤ j → id.toNat < (marketAt m j).toNat) := by
  constructor
  · intro g
    have pair := And.intro g.left g.right
    have bound := g.bound
    simp only [slots,List.length_map,List.length_range,List.getElem_map,List.getElem_range] at bound pair
    exact ⟨bound,pair⟩
  · rintro ⟨bound,left,right⟩
    constructor <;> simp only [slots,List.length_map,List.length_range,List.getElem_map,List.getElem_range]
    · exact bound
    · exact left
    · exact right

theorem readback {m out : Raw} {id : UInt32} (size : m.data.length = 1698)
    (sorted : (slots m).Pairwise before) (h : update m id = some out) :
    ∃ i, Gap (slots m) id.toNat i ∧
      slots out = (slots m).take i ++ fresh id :: (slots m).drop i := by
  obtain ⟨perm,orderedOut,_⟩ := SlotWire.readback size sorted h
  simp [update,Option.bind_eq_some_iff,Prod.exists] at h
  obtain ⟨_,_,ha,_⟩ := h
  have unused := (add_iff.mp ha).2.2.1
  obtain ⟨idx,gap,eq⟩ := locate (fresh id) (slots m) sorted unused
  refine ⟨idx,gap,Eq.trans ?_ eq⟩
  apply List.Perm.eq_of_pairwise _ orderedOut (ordered sorted unused)
    (perm.trans (retained _ _).symm)
  intro a b _ _ ab ba
  unfold before at ab ba
  omega

end Venue.Placement
