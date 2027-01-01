import RankOffer
import RestingSplit

namespace Program.RankOrder
open LeanSVM LeanSVM.Verify
open RankOffer (first)
variable {a b c : Ptr}

/-- Natural-number comparison in signed registration order. Higher
keys win. Prices and leg counts are complemented where smaller wins. -/
def beats : List Nat → List Nat → Prop
  | a::as, b::bs => b < a ∨ a = b ∧ beats as bs
  | _, _ => False

theorem self (k : List Nat) : ¬ beats k k := by
  induction k with
  | nil => exact id
  | cons a t ih => simp [beats,ih]

theorem trans {i j k : List Nat} (ij : beats i j) (jk : beats j k) : beats i k := by
  induction i generalizing j k with
  | nil => simp [beats] at ij
  | cons a tail ih =>
    cases j with
    | nil => simp [beats] at ij
    | cons b js =>
      cases k with
      | nil => simp [beats] at jk
      | cons c ks =>
        rw [beats] at ij jk ⊢
        rcases ij with h | ⟨rfl,h⟩ <;> rcases jk with u | ⟨rfl,u⟩
        · exact .inl (Nat.lt_trans u h)
        · exact .inl h
        · exact .inl u
        · exact .inr ⟨rfl,ih h u⟩

/-- The equal-length guard prevents a short list from acting as a
wildcard at the first missing coordinate. -/
theorem equal {i j : List Nat} (len : i.length = j.length)
    (ij : ¬ beats i j) (ji : ¬ beats j i) : i = j := by
  induction i generalizing j with
  | nil => cases j <;> simp_all
  | cons a tail ih =>
    cases j with
    | nil => simp at len
    | cons b js =>
      simp only [List.length_cons,Nat.succ.injEq] at len
      have same : a = b :=
        Nat.le_antisymm (Nat.le_of_not_lt (fun lt => ij (.inl lt)))
          (Nat.le_of_not_lt (fun lt => ji (.inl lt)))
      subst b
      exact congrArg (a :: ·) (ih len (fun h => ij (.inr ⟨rfl,h⟩))
        (fun h => ji (.inr ⟨rfl,h⟩)))

end Program.RankOrder
