import FundThrough

namespace Program.FundFresh
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundSpec FundingWire

def clock (slot time : Ptr) : RiskWire.Clock := ⟨slot.toNat,time.toBitVec.toInt⟩

theorem less (x y : Ptr) :
    Fund.signedLess x y = true ↔ x.toBitVec.toInt < y.toBitVec.toInt := by
  rw [Fund.signedLess,decide_eq_true_eq]
  exact OwnerDelegate.signedOrder y x

theorem age (slot time atSlot atTime slots duration : Ptr) (nonneg : atTime.toNat < 2^63) :
    Fund.fresh slot time atSlot atTime slots duration = true ↔
      slot.toNat ≤ atSlot.toNat ∧ atSlot.toNat - slot.toNat ≤ slots.toNat ∧
      0 ≤ time.toBitVec.toInt ∧ time.toBitVec.toInt ≤ atTime.toBitVec.toInt ∧
      atTime.toBitVec.toInt-time.toBitVec.toInt ≤ duration.toNat := by
  have x := time.toNat_lt
  have a := atSlot.toNat_lt
  simp only [Fund.fresh,Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,
    UInt64.toNat_sub,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
  omega

theorem reports (seen time slot now published pubTime : Ptr) (nonneg : now.toNat < 2^63) :
    (Fund.fresh seen time slot now 800 120 &&
      Fund.fresh published pubTime slot now 4000 600 &&
      Fund.fresh published pubTime seen time 800 120) = true ↔
    publication seen.toNat time.toBitVec.toInt (clock slot now) = true ∧
    Observation.recent (clock slot now) published.toNat pubTime.toBitVec.toInt = true ∧
    publication published.toNat pubTime.toBitVec.toInt (clock seen time) = true := by
  have one : Fund.fresh seen time slot now 800 120 = true ↔
      publication seen.toNat time.toBitVec.toInt (clock slot now) = true := by
    rw [age _ _ _ _ _ _ nonneg]
    simp [publication,clock,and_assoc]
    grind
  by_cases yes : Fund.fresh seen time slot now 800 120 = true
  · have bound : time.toNat < 2^63 := by
      have h := (age _ _ _ _ _ _ nonneg).mp yes
      have ht := time.toNat_lt
      simp only [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec] at h
      omega
    rw [Bool.and_eq_true,Bool.and_eq_true,yes,one.mp yes,age _ _ _ _ _ _ nonneg,age _ _ _ _ _ _ bound]
    simp [publication,Observation.recent,clock,and_assoc]
    grind
  · simp only [Bool.and_eq_true,one] at *
    simp [yes]

theorem expiry (now expires : UInt64) (nonneg : now.toNat < 2^63) :
    (expires < 0x8000000000000000 ∧ now < expires) ↔ now.toBitVec.toInt < expires.toBitVec.toInt := by
  have := expires.toNat_lt
  simp only [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec,UInt64.lt_iff_toNat_lt,
    show (0x8000000000000000:UInt64).toNat = 2^63 by rfl]
  omega

end Program.FundFresh
