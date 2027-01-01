import LaneStart
import LaneStartReturn

namespace Program.LaneStartChecked
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneStartRule
variable {root marginSeq assigned maximum budgetSeq amount lots : UInt64} {children : UInt16}

theorem fits : LaneStart.admissible assigned maximum lots = true ↔
    assigned.toNat + lots.toNat ≤ maximum.toNat := by
  simp only [LaneStart.admissible,Bool.and_eq_true,decide_eq_true_eq]
  by_cases h : assigned ≤ maximum
  · simp only [UInt64.le_iff_toNat_le,UInt64.toNat_sub_of_le _ _ h]
    omega
  · simp only [h,false_and,false_iff]
    rw [UInt64.le_iff_toNat_le] at h
    omega

def checked (root marginSeq assigned maximum budgetSeq amount lots : UInt64) (children : UInt16) :=
  (lots > 0 && lots ≤ 100000000) && LaneStart.admissible assigned maximum lots &&
  budgetSeq != 0xffffffffffffffff &&
  Transfer.allowed 1000000000000000 root 0 amount && children < 65535 &&
  marginSeq != 0xffffffffffffffff

theorem exactGuard :
    checked root marginSeq assigned maximum budgetSeq amount lots children = true ↔
    Allowed ⟨root.toNat,children.toNat,marginSeq.toNat,assigned.toNat,maximum.toNat,budgetSeq.toNat⟩
      ⟨amount.toNat,lots.toNat⟩ := by
  simp only [checked,Bool.and_eq_true,decide_eq_true_eq,bne_iff_ne,Transfer.allowed_iff,fits,
    UInt64.le_iff_toNat_le,gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt16.lt_iff_toNat_lt,
    ne_eq,← UInt64.toNat_inj,Allowed,LaneEndCredit.limit]
  have := maximum.toNat_lt
  have := marginSeq.toNat_lt
  have := budgetSeq.toNat_lt
  simp
  omega

theorem values (yes : checked root marginSeq assigned maximum budgetSeq amount lots children = true) :
    (assigned+lots).toNat = assigned.toNat+lots.toNat ∧ (root-amount).toNat = root.toNat-amount.toNat ∧
    (children+1).toNat = children.toNat+1 ∧ (budgetSeq+1).toNat = budgetSeq.toNat+1 ∧
    (marginSeq+1).toNat = marginSeq.toNat+1 := by
  have ok := exactGuard.mp yes
  simp only [Allowed] at ok
  have amt : amount ≤ root := UInt64.le_iff_toNat_le.mpr (by omega)
  simp only [UInt64.toNat_add,UInt16.toNat_add,UInt64.toNat_sub_of_le _ _ amt,
    UInt64.toNat_one,UInt16.toNat_one]
  simp [Nat.mod_eq_of_lt (show assigned.toNat + lots.toNat < 2^64 by omega),
    Nat.mod_eq_of_lt (show children.toNat+1 < 2^16 by omega),
    Nat.mod_eq_of_lt (show budgetSeq.toNat+1 < 2^64 by omega),
    Nat.mod_eq_of_lt (show marginSeq.toNat+1 < 2^64 by omega)]

end Program.LaneStartChecked
