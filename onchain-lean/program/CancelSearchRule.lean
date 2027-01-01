import PlaceIndex

namespace Program.CancelSearchRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire
open PlaceIndex (market count)
variable {ma : Raw} {wanted base size i : Nat}

/-- Model the pinned slice search on any decoded vector. The cancellation
handler maps every insertion point to the same missing-market error. -/
def binary (ma : Raw) (wanted base size : Nat) : Option Nat :=
  if _more : 1 < size then
    let mid := base + size/2
    binary ma wanted (if wanted < market ma mid then base else mid) (size - size/2)
  else if size = 0 then none
  else if market ma base = wanted then some base else none
termination_by size
decreasing_by omega

def lookup (ma : Raw) (wanted : Nat) := binary ma wanted 0 (count ma)

def Ordered (ma : Raw) :=
  ∀ j k, j < k → k < count ma → market ma j < market ma k

/-- Every returned index is in the original window and actually matches,
including when order or uniqueness has yet to be established. -/
theorem hit (ok : binary ma wanted base size = some i) :
    base ≤ i ∧ i < base+size ∧ market ma i = wanted := by
  induction size using Nat.strongRecOn generalizing base with
  | ind size ih =>
    rw [binary] at ok
    split at ok
    · next more =>
      obtain ⟨lo,hi,eq⟩ := ih (size-size/2) (by omega) ok
      exact ⟨by split at lo <;> omega,by split at hi <;> omega,eq⟩
    · split at ok
      · cases ok
      · split at ok
        · cases ok
          exact ⟨Nat.le_refl _,by omega,by assumption⟩
        · cases ok

theorem complete (sorted : Ordered ma) (cap : base+size ≤ count ma)
    (lo : base ≤ i) (hi : i < base+size) (eq : market ma i = wanted) :
    binary ma wanted base size = some i := by
  induction size using Nat.strongRecOn generalizing base with
  | ind size ih =>
    rw [binary]
    split
    · next more =>
      let mid := base+size/2
      have bound : mid < count ma := by unfold mid;omega
      have side : wanted < market ma mid ↔ i < mid := by
        constructor
        · intro less
          by_cases same : i = mid
          · rw [same] at eq;omega
          by_cases after : mid < i
          · have := sorted mid i after (by omega);omega
          omega
        · intro before
          rw [← eq]
          exact sorted i mid before bound
      apply ih _ (by omega)
      all_goals
        split
        · next left => have h := side.mp left;unfold mid at h;omega
        · next right => have h := mt side.mpr right;unfold mid at h;omega
    · have same : base = i := by omega
      rw [ite_eq_right (by omega : size ≠ 0),same,eq,ite_eq_left rfl]

theorem found (ok : lookup ma wanted = some i) : i < count ma ∧ market ma i = wanted := by
  obtain ⟨_,hi,eq⟩ := hit ok
  exact ⟨by omega,eq⟩

theorem ordered (sorted : Ordered ma) :
    lookup ma wanted = some i ↔ i < count ma ∧ market ma i = wanted :=
  ⟨found,fun ⟨lt,eq⟩ => complete sorted (by omega) (Nat.zero_le _) (by omega) eq⟩

theorem missing (sorted : Ordered ma) :
    lookup ma wanted = none ↔ ∀ i, i < count ma → market ma i ≠ wanted := by
  constructor
  · intro absent i small matchId
    have yes := (ordered sorted).mpr ⟨small,matchId⟩
    rw [absent] at yes
    cases yes
  · intro no
    cases e : lookup ma wanted with
    | none => rfl
    | some i => exact (no i (found e).1 (found e).2).elim

end Program.CancelSearchRule
