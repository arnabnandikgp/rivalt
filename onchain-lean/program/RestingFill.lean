import RestingShare

namespace Program.RestingFill
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RestingCalc (share portion nextRevision)
open RestingShare (due)
variable {s t : SvmState} {amount risk left placed : UInt64} {a b : Nat}
    {fee quantity charge remaining actual expected : UInt64} {partialOK : Bool}

abbrev Eligible (placed remaining fee quantity charge : UInt64) (partialOK : Bool) :=
  0 < quantity.toNat ∧ quantity.toNat ≤ remaining.toNat ∧
    (partialOK = true ∨ quantity = remaining) ∧ remaining.toNat ≤ placed.toNat ∧
    0 < charge.toNat ∧ charge.toNat ≤ fee.toNat

def remainingFee (left fee charge : Nat) := if left = 0 then 0 else fee - charge

def lock (placed risk remaining fee quantity charge : Nat) :=
  due risk (remaining - quantity) placed + remainingFee (remaining - quantity) fee charge

theorem revisionStep : nextRevision actual expected s = .ok amount t ↔
    actual = expected ∧ amount.toNat = actual.toNat + 1 ∧ t = s := by
  have inc : actual ≠ 0xffffffffffffffff ↔ actual.toNat + 1 < 2^64 := by
    have := actual.toNat_lt
    rw [ne_eq,← UInt64.toNat_inj,show (0xffffffffffffffff:UInt64).toNat = 18446744073709551615 by rfl]
    omega
  simp only [nextRevision,bind_ok_iff,OwnerContext.one,require_ok_iff,pure_ok_iff,
    Bool.and_eq_true,beq_iff_eq,bne_iff_ne,inc]
  constructor
  · rintro ⟨_,⟨⟨same,fit⟩,rfl⟩,rfl,rfl⟩
    exact ⟨same,u64_add_toNat_noWrap (by exact fit),rfl⟩
  · rintro ⟨same,eq,rfl⟩
    have fit := eq ▸ amount.toNat_lt
    exact ⟨_,⟨⟨same,fit⟩,rfl⟩,UInt64.toNat_inj.mp (eq.trans
      (u64_add_toNat_noWrap (a := actual) (b := 1) (by exact fit)).symm),rfl⟩

theorem expressed (valid : Eligible placed remaining fee quantity charge partialOK)
    (bound : placed.toNat ≤ 100000000) :
    (share risk (remaining-quantity) placed).toNat +
      (if remaining-quantity == 0 then (0 : UInt64) else fee-charge).toNat =
    lock placed.toNat risk.toNat remaining.toNat fee.toNat quantity.toNat charge.toNat := by
  obtain ⟨pos,le,_,cap,_,budget⟩ := valid
  have sub := u64_sub_toNat_noWrap le
  rw [RestingShare.exactShare (by omega) bound (by omega),sub,lock,remainingFee]
  have zero : (remaining - quantity == 0) = true ↔ remaining.toNat - quantity.toNat = 0 := by
    rw [beq_iff_eq,← UInt64.toNat_inj,sub,UInt64.toNat_zero]
  simp only [zero]
  split
  · rfl
  · rw [u64_sub_toNat_noWrap budget]

theorem checked (bound : placed.toNat ≤ 100000000) :
    portion placed risk remaining fee quantity charge partialOK s = .ok amount t ↔
    Eligible placed remaining fee quantity charge partialOK ∧
    amount.toNat = lock placed.toNat risk.toNat remaining.toNat fee.toNat quantity.toNat charge.toNat ∧
    t = s := by
  have guard :
      (0 < quantity && quantity <= remaining && (partialOK || quantity == remaining)
        && remaining <= placed && 0 < charge && charge <= fee) = true ↔
      Eligible placed remaining fee quantity charge partialOK := by
    simp only [Bool.and_eq_true,Bool.or_eq_true,decide_eq_true_eq,beq_iff_eq,Eligible,
      UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,UInt64.toNat_zero,and_assoc]
  rw [portion,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,first,rest⟩
    obtain ⟨h,rfl⟩ := (require_ok_iff ..).mp first
    have valid := guard.mp h
    obtain ⟨⟨⟩,_,test,last⟩ := (bind_ok_iff ..).mp rest
    obtain ⟨fit,rfl⟩ := (require_ok_iff ..).mp test
    obtain ⟨eq,rfl⟩ := (pure_ok_iff ..).mp last
    exact ⟨valid,((PackedAmount.sum _ _ _).mp ⟨of_decide_eq_true fit,eq⟩).trans (expressed valid bound),rfl⟩
  · rintro ⟨valid,eq,rfl⟩
    rw [← expressed valid bound] at eq
    obtain ⟨fit,add⟩ := (PackedAmount.sum _ _ _).mpr eq
    exact ⟨_,(require_ok_iff ..).mpr ⟨guard.mpr valid,rfl⟩,
      (bind_ok_iff ..).mpr ⟨(),_,(require_ok_iff ..).mpr ⟨decide_eq_true fit,rfl⟩,
        (pure_ok_iff ..).mpr ⟨add,rfl⟩⟩⟩

end Program.RestingFill
