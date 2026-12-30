import MakerQuoteArea

namespace Program.MakerQuoteSpread
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape
open MakerQuoteArea (point rate spread)
variable {x : Bytes} {p c i k j : Nat}

theorem active (lad : Ladder x p c) (h : i < c) : Active x p i := by
  have r := lad.2 i (Nat.lt_of_lt_of_le h lad.1)
  rwa [ite_eq_left h] at r

theorem succ (x : Bytes) (p i : Nat) :
    start x p (i+1) = (region x p i).stop := by simp [start]

theorem ordered (lad : Ladder x p c) (lt : i < k) (h : k ≤ c) :
    (region x p i).stop ≤ start x p k := by
  induction k with
  | zero => omega
  | succ n ih =>
    rw [succ]
    by_cases eq : i = n
    · subst i;exact Nat.le_refl _
    · exact Nat.le_trans (ih (by omega) (by omega)) (Nat.le_of_lt (active lad (show n < c by omega)).1)

def Covers (x : Bytes) (p i j : Nat) :=
  start x p i ≤ j ∧ j < (region x p i).stop

theorem locate (bound : j < depth x p c) : ∃ i, i < c ∧ Covers x p i j := by
  induction c with
  | zero => simp [depth] at bound
  | succ n ih =>
    by_cases e : j < depth x p n
    · obtain ⟨i,hi,r⟩ := ih e
      exact ⟨i,by omega,r⟩
    · simp [depth] at bound
      exact ⟨n,by omega,Nat.le_of_not_lt e,bound⟩

theorem unique (lad : Ladder x p c) (h : i < c) (r : Covers x p i j)
    (hk : k < 8) (ne : k ≠ i) : point x p j k = 0 := by
  refine ite_eq_right ?_
  intro s
  by_cases used : k < c
  · rcases Nat.lt_or_gt_of_ne ne with lt|gt
    · exact Nat.not_lt.mpr (Nat.le_trans (ordered lad lt (Nat.le_of_lt h)) r.1) s.2
    · exact Nat.not_lt.mpr (Nat.le_trans (ordered lad gt (Nat.le_of_lt used)) s.1) r.2
  · have zero := lad.2 k hk
    rw [ite_eq_right used] at zero
    have := s.2
    simp [zero] at this

theorem one (f : Nat → Nat) (l : List Nat) (d : l.Nodup) (mem : i ∈ l)
    (off : ∀ k ∈ l, k ≠ i → f k = 0) : (l.map f).sum = f i := by
  induction l with
  | nil => simp at mem
  | cons k l ih =>
    obtain ⟨fresh,rest⟩ := List.nodup_cons.mp d
    rw [List.map_cons,List.sum_cons]
    rcases List.mem_cons.mp mem with eq|mem
    · subst k
      have all : ∀ a ∈ l, f a = 0 := fun a ha =>
        off a (List.mem_cons_of_mem _ ha) (fun eq => fresh (eq ▸ ha))
      have zero : (l.map f).sum = 0 := by
        rw [List.map_congr_left all]
        clear all fresh rest ih off
        induction l <;> simp_all
      rw [zero,Nat.add_zero]
    · rw [off k (by simp) (fun eq => fresh (eq ▸ mem)),Nat.zero_add]
      exact ih rest mem fun a ha => off a (List.mem_cons_of_mem _ ha)

theorem selected (lad : Ladder x p c) (h : i < c) (r : Covers x p i j) :
    spread x p j = rate x p i j := by
  have small := Nat.lt_of_lt_of_le h lad.1
  unfold spread
  rw [one _ _ List.nodup_range (List.mem_range.mpr small)
    (fun k hk => unique lad h r (List.mem_range.mp hk))]
  exact ite_eq_left r

end Program.MakerQuoteSpread
