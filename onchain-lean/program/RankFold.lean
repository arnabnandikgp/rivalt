import RankChoice

namespace Program.RankFold
open LeanSVM LeanSVM.Verify
open RankChoice (Offer ahead improves correct trans equal)
variable {buy : Bool} {i j : Offer} {xs ys : List Offer} {prior : Option Offer}

/-- Retain the previous choice on exact ties. The input list contains
only allocations that have passed the caller's eligibility checks. -/
def update (buy : Bool) (prior : Option Offer) (i : Offer) : Option Offer :=
  match prior with
  | none => some i
  | some old => if improves buy i old then some i else some old

def winner (buy : Bool) (xs : List Offer) := xs.foldl (update buy) none

def Best (buy : Bool) (xs : List Offer) (i : Offer) :=
  i ∈ xs ∧ ∀ j ∈ xs, ¬ ahead buy j i

def Summary (buy : Bool) (xs : List Offer) : Option Offer → Prop
  | none => xs = []
  | some i => Best buy xs i

theorem extend (h : Summary buy xs prior) :
    Summary buy (xs ++ [i]) (update buy prior i) := by
  cases prior with
  | none =>
    change xs = [] at h
    subst xs
    refine ⟨by simp,?_⟩
    intro j mem
    have : j = i := by simpa using mem
    subst j
    exact RankOrder.self _
  | some old =>
    obtain ⟨used,best⟩ := h
    rw [update]
    split
    · rename_i replace
      have forward := correct.mp replace
      refine ⟨by simp,?_⟩
      intro j mem
      rcases List.mem_append.mp mem with prev | last
      · exact fun ahead => best j prev (trans ahead forward)
      · have : j = i := by simpa using last
        subst j
        exact RankOrder.self _
    · rename_i keep
      refine ⟨List.mem_append.mpr (.inl used),?_⟩
      intro j mem
      rcases List.mem_append.mp mem with prev | last
      · exact best j prev
      · have : j = i := by simpa using last
        subst j
        exact fun better => keep (correct.mpr better)

theorem scan (h : Summary buy xs prior) (ys : List Offer) :
    Summary buy (xs ++ ys) (ys.foldl (update buy) prior) := by
  induction ys generalizing xs prior with
  | nil => simpa using h
  | cons y ys ih =>
    rw [List.foldl_cons,← List.singleton_append,← List.append_assoc]
    exact ih (extend h)

theorem result (buy : Bool) (xs : List Offer) : Summary buy xs (winner buy xs) :=
  scan (xs:=[]) (prior:=none) (buy:=buy) rfl xs

theorem unique (hi : Best buy xs i) (hj : Best buy xs j) : i = j :=
  equal (hj.2 _ hi.1) (hi.2 _ hj.1)

theorem chosen : winner buy xs = some i ↔ Best buy xs i := by
  have h := result buy xs
  cases sel : winner buy xs with
  | none =>
    rw [sel] at h
    change xs = [] at h
    simp [h,Best]
  | some j =>
    rw [sel] at h
    exact ⟨fun eq => (Option.some.inj eq) ▸ h,fun ok => congrArg some (unique h ok)⟩

theorem noFill : winner buy xs = none ↔ xs = [] := by
  constructor
  · intro eq
    have h := result buy xs
    rw [eq] at h
    exact h
  · rintro rfl
    rfl

end Program.RankFold
