import RankFold

namespace Program.RankPages
open LeanSVM LeanSVM.Verify
open RankChoice (Offer)
variable {buy : Bool} {i j : Offer} {xs ys : List Offer}

open RankFold (winner Best chosen noFill unique)

/-- Only the pages of the economic winner are tested. Page identity
is supplied by the caller. This is a specification of the final gate. -/
inductive Decision where
  | unavailable
  | missing (selected : Offer)
  | fill (selected : Offer)

def prepared (need : Offer → List (BitVec 256)) (provided : List (BitVec 256)) (i : Offer) : Bool :=
  (need i).all fun id => provided.contains id

def select (buy : Bool) (xs : List Offer) (need : Offer → List (BitVec 256))
    (provided : List (BitVec 256)) : Decision :=
  match winner buy xs with
  | none => .unavailable
  | some best => if prepared need provided best then .fill best else .missing best

variable {need : Offer → List (BitVec 256)} {provided : List (BitVec 256)}

theorem available :
    prepared need provided i = true ↔ ∀ id ∈ need i, id ∈ provided := by
  simp [prepared]

theorem filled :
    select buy xs need provided = .fill i ↔
      Best buy xs i ∧ ∀ id ∈ need i, id ∈ provided := by
  rw [← available,← chosen,select]
  cases winner buy xs with
  | none => simp
  | some j =>
    by_cases eq : j = i
    · subst j
      cases h : prepared need provided i <;> simp [h]
    · cases h : prepared need provided j <;> simp [h,eq]

theorem missing (h : Best buy xs i) (absent : ∃ id ∈ need i, id ∉ provided) :
    select buy xs need provided = .missing i ∧
    ∀ j, select buy xs need provided ≠ .fill j := by
  obtain ⟨id,req,miss⟩ := absent
  have no : ¬ prepared need provided i = true := fun ok => miss (available.mp ok id req)
  simp [select,chosen.mpr h,no]

theorem unavailable :
    select buy xs need provided = .unavailable ↔ xs = [] := by
  rw [← noFill (buy:=buy),select]
  cases winner buy xs with
  | none => simp
  | some j => cases h : prepared need provided j <;> simp [h]

/-- If enumeration finishes with the same eligible projections, price
ties, duplicate vector occurrences and visit order cannot change the
projected winner or turn a missing winning page into a substitute fill. -/
theorem invariant (same : ∀ o, o ∈ xs ↔ o ∈ ys) :
    select buy xs need provided = select buy ys need provided := by
  have complete : winner buy xs = winner buy ys := by
    cases e : winner buy xs with
    | none =>
      have h := noFill.mp e
      rw [h] at same
      have empty : ys = [] := by
        cases ys with
        | nil => rfl
        | cons a t => exact False.elim (List.not_mem_nil ((same a).mpr (by simp)))
      rw [empty]
      rfl
    | some o =>
      obtain ⟨used,best⟩ := chosen.mp e
      exact (chosen.mpr ⟨(same o).mp used,fun j mem => best j ((same j).mpr mem)⟩).symm
  rw [select,select,complete]

end Program.RankPages
