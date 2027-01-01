import FillAmount
import RestingSplit

namespace Program.FillVolume
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FillAmount (support within volume gross)
variable {a b c x y z q : Ptr}

/-- Guarded remainders exclude wrapped quantities and wrapped price sums. -/
theorem fits :
    within q a b c = true ↔ a.toNat+b.toNat+c.toNat ≤ q.toNat := by
  simp only [within,Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le]
  constructor
  · rintro ⟨⟨lo,mid⟩,hi⟩
    rw [u64_sub_toNat_noWrap mid,u64_sub_toNat_noWrap lo] at hi
    rw [u64_sub_toNat_noWrap lo] at mid
    omega
  · intro h
    have lo : a.toNat ≤ q.toNat := by omega
    have mid : b.toNat ≤ (q-a).toNat := by rw [u64_sub_toNat_noWrap lo];omega
    exact ⟨⟨lo,mid⟩,by rw [u64_sub_toNat_noWrap mid,u64_sub_toNat_noWrap lo];omega⟩

theorem sum (ok : a.toNat+b.toNat+c.toNat < 2^64) :
    (gross a b c).toNat = a.toNat+b.toNat+c.toNat := by
  have low : (a+b).toNat = a.toNat+b.toNat := u64_add_toNat_noWrap (by omega)
  rw [gross,u64_add_toNat_noWrap (by rw [low];exact ok),low]

theorem volumeIff : volume q a b c = true ↔
    0 < q.toNat ∧ q.toNat ≤ 200000000 ∧ a.toNat+b.toNat+c.toNat = q.toNat := by
  simp only [volume,Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,
    UInt64.lt_iff_toNat_lt,UInt64.toNat_zero,fits,beq_iff_eq,← UInt64.toNat_inj,and_assoc]
  change 0 < q.toNat ∧ q.toNat ≤ 200000000 ∧
    a.toNat+b.toNat+c.toNat ≤ q.toNat ∧ (gross a b c).toNat = q.toNat ↔ _
  have bound := q.toNat_lt
  constructor
  · rintro ⟨lo,hi,le,eq⟩
    rw [sum (by omega)] at eq
    exact ⟨lo,hi,eq⟩
  · rintro ⟨lo,hi,eq⟩
    exact ⟨lo,hi,by omega,(sum (by omega)).trans eq⟩

theorem paired : ((a == 0) == (x == 0)) = true ↔ (a.toNat = 0 ↔ x.toNat = 0) := by
  rw [beq_iff_eq,Bool.eq_iff_iff]
  simp only [beq_iff_eq,← UInt64.toNat_inj,UInt64.toNat_zero]

theorem supportIff : support a b c x y z = true ↔
    (a.toNat = 0 ∨ b.toNat = 0 ∨ c.toNat = 0) ∧
    (a.toNat = 0 ↔ x.toNat = 0) ∧ (b.toNat = 0 ↔ y.toNat = 0) ∧
    (c.toNat = 0 ↔ z.toNat = 0) := by
  simp only [support,Bool.and_eq_true,paired]
  simp only [Bool.or_eq_true,beq_iff_eq,
    ← UInt64.toNat_inj,UInt64.toNat_zero,or_assoc,and_assoc]

end Program.FillVolume
