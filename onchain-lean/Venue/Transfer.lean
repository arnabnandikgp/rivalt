import Venue.Custody

/-! Checked moves between funded balances. Token transfers have the full word
range. Internal movements instead have the clearing allocation bound. -/
namespace Venue.Transfer

def next (x : UInt64) : Option UInt64 :=
  if x < Custody.largest then some (x + 1) else none

theorem next_iff {x y : UInt64} :
    next x = some y ↔ y.toNat = x.toNat + 1 := by
  have hx := x.toNat_lt
  have hy := y.toNat_lt
  have h : Custody.largest.toNat = 18446744073709551615 := rfl
  have one : (1 : UInt64).toNat = 1 := rfl
  unfold next
  simp only [UInt64.lt_iff_toNat_lt]
  split
  · rw [Option.some.injEq, ← UInt64.toNat_inj, UInt64.toNat_add, one,
      Nat.mod_eq_of_lt (by omega)]
    omega
  · simp only [reduceCtorEq, false_iff]
    omega

@[inline] def allowed (bound source destination amount : UInt64) : Bool :=
  0 < amount && amount ≤ source && source ≤ bound &&
    destination ≤ bound && amount ≤ bound - destination

def move (bound source destination amount : UInt64) : Option (UInt64 × UInt64) :=
  if allowed bound source destination amount then
    some (source - amount, destination + amount)
  else none

theorem move_iff {b s d n l r : UInt64} :
    move b s d n = some (l, r) ↔
      0 < n.toNat ∧ s.toNat ≤ b.toNat ∧ l.toNat + n.toNat = s.toNat ∧
      r.toNat = d.toNat + n.toNat ∧ r.toNat ≤ b.toNat := by
  have hb := b.toNat_lt
  simp only [move, allowed, Bool.and_eq_true, decide_eq_true_eq,
    UInt64.lt_iff_toNat_lt, UInt64.toNat_zero, UInt64.le_iff_toNat_le]
  split
  · next h =>
      have hn := UInt64.le_iff_toNat_le.mpr h.1.1.1.2
      rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr h.1.2)] at h
      rw [Option.some.injEq, Prod.mk.injEq, ← UInt64.toNat_inj, ← UInt64.toNat_inj,
        UInt64.toNat_sub_of_le _ _ hn, UInt64.toNat_add, Nat.mod_eq_of_lt (by omega)]
      omega
  · next h =>
      simp only [reduceCtorEq, false_iff]
      by_cases hd : d ≤ b
      · rw [UInt64.toNat_sub_of_le _ _ hd] at h
        omega
      · rw [UInt64.le_iff_toNat_le] at hd
        omega

theorem conserves {b s d n l r : UInt64} (h : move b s d n = some (l, r)) :
    l.toNat + r.toNat = s.toNat + d.toNat ∧ move b r l n = some (d, s) := by
  have := move_iff.mp h
  rw [move_iff]
  omega

theorem allowed_iff (b s d n : UInt64) :
    allowed b s d n = true ↔
    0 < n.toNat ∧ n.toNat ≤ s.toNat ∧ s.toNat ≤ b.toNat ∧ d.toNat + n.toNat ≤ b.toNat := by
  simp only [allowed, Bool.and_eq_true, decide_eq_true_eq, UInt64.lt_iff_toNat_lt,
    UInt64.toNat_zero, UInt64.le_iff_toNat_le]
  by_cases hd : d ≤ b
  · rw [UInt64.toNat_sub_of_le _ _ hd]
    omega
  · rw [UInt64.le_iff_toNat_le] at hd
    omega

end Venue.Transfer
