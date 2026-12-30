import MakerQuoteSpread

namespace Program.MakerQuoteSlope
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape
open MakerQuoteArea (rate spread)
open MakerQuoteSpread
variable {x : Bytes} {p c i j k : Nat}

theorem price (r : Covers x p i j) : rate x p i j ≤ last x p i := by
  unfold rate last
  exact Nat.add_le_add_left (Nat.mul_le_mul_left _ (by unfold Covers at r; omega)) _

theorem limit (lad : Ladder x p c) (bound : j < depth x p c) :
    spread x p j ≤ 1000000 := by
  obtain ⟨i,h,r⟩ := locate bound
  rw [selected lad h r]
  exact Nat.le_trans (price r) (active lad h).2.2.2.2.2

theorem adjacent (lad : Ladder x p c) (bound : j+1 < depth x p c) :
    spread x p j ≤ spread x p (j+1) := by
  obtain ⟨i,h,r⟩ := locate (show j < depth x p c by omega)
  rw [selected lad h r]
  by_cases stay : j+1 < (region x p i).stop
  · have r' : Covers x p i (j+1) := ⟨Nat.le.step r.1,stay⟩
    rw [selected lad h r']
    exact Nat.add_le_add_left (Nat.mul_le_mul_left _ (by omega)) _
  have more : i+1 < c := by
    apply Classical.byContradiction
    intro eq
    obtain rfl : c = i+1 := by omega
    simp [depth] at bound
    omega
  have enter : start x p (i+1) = j+1 := by
    rw [succ]
    have := r.2
    omega
  have act := active lad more
  have r' : Covers x p (i+1) (j+1) := by
    have := act.1
    unfold Covers
    omega
  rw [selected lad more r']
  have prior := act.2.2.1.resolve_left (by omega)
  rw [Nat.add_sub_cancel] at prior
  exact Nat.le_trans (price r) (Nat.le_trans prior (Nat.le_add_right _ _))

theorem monotone (lad : Ladder x p c) (le : j ≤ k) (bound : k < depth x p c) :
    spread x p j ≤ spread x p k := by
  induction k with
  | zero =>
    obtain rfl : j = 0 := by omega
    exact Nat.le_refl _
  | succ n ih =>
    by_cases eq : j = n+1
    · rw [eq];exact Nat.le_refl _
    exact Nat.le_trans (ih (by omega) (by omega)) (adjacent lad bound)

end Program.MakerQuoteSlope
