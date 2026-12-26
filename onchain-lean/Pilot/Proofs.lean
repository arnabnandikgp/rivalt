import Pilot.Terms

namespace Pilot

theorem fits_iff (total a b c : UInt64) :
    fits total a b c = true ↔ a.toNat + b.toNat + c.toNat ≤ total.toNat := by
  simp only [fits, Bool.and_eq_true, decide_eq_true_eq]
  by_cases ha : a ≤ total
  · have first := UInt64.toNat_sub_of_le _ _ ha
    by_cases hb : b ≤ total - a
    · have second := UInt64.toNat_sub_of_le _ _ hb
      simp only [UInt64.le_iff_toNat_le] at *
      omega
    · simp only [UInt64.le_iff_toNat_le] at *
      omega
  · simp only [UInt64.le_iff_toNat_le] at *
    omega

theorem permits_iff (cash held dues amount : UInt64) :
    permits cash held dues amount = true ↔
    0 < amount.toNat ∧ held.toNat + dues.toNat + amount.toNat ≤ cash.toNat := by
  simp only [permits, Bool.and_eq_true, decide_eq_true_eq, fits_iff,
    UInt64.lt_iff_toNat_lt, UInt64.toNat_zero]
  omega

theorem accepts_iff (left right fee maxFee limit : UInt64) :
    accepts left right fee maxFee limit = true ↔
    fee.toNat ≤ maxFee.toNat ∧ left.toNat + right.toNat + fee.toNat ≤ limit.toNat := by
  simp only [accepts, Bool.and_eq_true, decide_eq_true_eq, fits_iff, UInt64.le_iff_toNat_le]

theorem collection_and_exit (cash active held vault settlement other dues amount : UInt64)
    (admitted : permits cash held dues amount)
    (participant : cash ≤ active)
    (backing : active.toNat + settlement.toNat + other.toNat ≤ vault.toNat) :
    let afterCash := cash - dues - amount
    let afterActive := active - dues - amount
    let afterVault := vault - amount
    let afterSettlement := settlement + dues
    held ≤ afterCash ∧ afterActive.toNat - afterCash.toNat = active.toNat - cash.toNat ∧
    afterSettlement.toNat = settlement.toNat + dues.toNat ∧
    afterVault.toNat + amount.toNat = vault.toNat ∧
    afterVault.toNat - (afterActive.toNat + afterSettlement.toNat + other.toNat) =
      vault.toNat - (active.toNat + settlement.toNat + other.toNat) := by
  have h := (permits_iff cash held dues amount).mp admitted
  dsimp
  have h₁ := UInt64.le_iff_toNat_le.mp participant
  have h₂ := UInt64.toNat_lt vault
  have cashDue := UInt64.toNat_sub_of_le cash dues (UInt64.le_iff_toNat_le.mpr (by omega))
  have activeDue := UInt64.toNat_sub_of_le active dues (UInt64.le_iff_toNat_le.mpr (by omega))
  rw [UInt64.le_iff_toNat_le,
    UInt64.toNat_sub_of_le (cash - dues) amount (UInt64.le_iff_toNat_le.mpr (by omega)),
    UInt64.toNat_sub_of_le (active - dues) amount (UInt64.le_iff_toNat_le.mpr (by omega)),
    UInt64.toNat_sub_of_le vault amount (UInt64.le_iff_toNat_le.mpr (by omega)),
    UInt64.toNat_add, Nat.mod_eq_of_lt (by omega)]
  omega

theorem deposit (cash active vault wallet amount : UInt64)
    (participant : cash ≤ active) (backing : active ≤ vault)
    (funded : amount ≤ wallet) (room : vault.toNat + amount.toNat < 2^64) :
    (cash + amount).toNat = cash.toNat + amount.toNat ∧
    (active + amount).toNat = active.toNat + amount.toNat ∧
    (vault + amount).toNat + (wallet - amount).toNat = vault.toNat + wallet.toNat ∧
    (vault + amount).toNat - (active + amount).toNat = vault.toNat - active.toNat := by
  rw [UInt64.toNat_sub_of_le _ _ funded]
  simp only [UInt64.le_iff_toNat_le, UInt64.toNat_add] at *
  rw [Nat.mod_eq_of_lt (show cash.toNat + amount.toNat < 2^64 by omega),
    Nat.mod_eq_of_lt (show active.toNat + amount.toNat < 2^64 by omega),
    Nat.mod_eq_of_lt room]
  omega

theorem accepted_total (left right fee maxFee limit : UInt64)
    (h : accepts left right fee maxFee limit) :
    (left + right + fee).toNat = left.toNat + right.toNat + fee.toNat := by
  have sum := (accepts_iff left right fee maxFee limit).mp h
  have bound := UInt64.toNat_lt limit
  rw [UInt64.toNat_add, UInt64.toNat_add,
    Nat.mod_eq_of_lt (show left.toNat + right.toNat < 2^64 by omega),
    Nat.mod_eq_of_lt (by omega)]

theorem fee_rounding (gross : UInt64) (bound : gross.toNat ≤ 5002) :
    let fee := (routeFee gross).toNat
    gross.toNat ≤ 5000 * fee ∧ 5000 * fee < gross.toNat + 5000 := by
  simp only [routeFee, UInt64.toNat_div, UInt64.toNat_add]
  change gross.toNat ≤ 5000 * ((gross.toNat + 4999) % 2^64 / 5000) ∧
    5000 * ((gross.toNat + 4999) % 2^64 / 5000) < gross.toNat + 5000
  omega

theorem boundary :
    permits 100 4 16 80 = true ∧ permits 100 4 16 81 = false ∧
    accepts 2500 2501 2 2 5003 = true ∧ accepts 2500 2501 2 2 5002 = false ∧
    accepts 0xffffffffffffffff 1 0 0 1 = false := by decide

end Pilot
