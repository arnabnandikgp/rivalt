import ReceiptMaterialData
import ReceiptFinalEvent

namespace Program.ReceiptMaterialRightsMath
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open ReceiptMaterialRule
open ReceiptFinalHistorical
variable {b : Bundle}

/-- The signed contribution is consumed once. Only positive value leaves
settlement resources. Only negative value consumes the write-off budget. -/
theorem split (b : Bundle) :
    (credit b : Int) - cancelled b = value b ∧ (credit b = 0 ∨ cancelled b = 0) := by
  unfold credit cancelled
  omega

theorem journal (b : Bundle) :
    -value b - (-(credit b : Int)) + (-(cancelled b : Int)) = 0 := by
  have := (split b).1
  omega

theorem balanced (b : Bundle) (T S X : Int) :
    (T - value b) - (S - credit b) + (X - cancelled b) = T - S + X := by
  have := journal b
  omega

/-- Both signs of aggregate quantity give the same upper bound on
signed equity. The mixed case reserves the lesser of two claim caps. -/
theorem limits {r : OrderRule.Row} (valid : amounts r) :
    -(deficit r : Int) ≤ equity r ∧ equity r ≤ claims r := by
  obtain ⟨inside,eq,_,_,bound,_⟩ := valid
  have upper : equity r ≤ top r := by
    unfold interval at inside
    unfold top
    split at inside <;> rename_i h <;> simp only [h,ite_true,ite_false] <;> omega
  unfold bounds at bound
  split at bound
  · omega
  split at bound <;> omega

theorem progress (h : allowed b) :
    0 < remaining b.g ∧ remaining b.g - 1 < members b.r ∧
    paid b.g + credit b ≤ claims b.r ∧ debt b.g + cancelled b ≤ deficit b.r ∧
    (remaining b.g - 1 = 0 → after b = 0) ∧
    equity b.r - ((paid b.g + credit b : Nat) : Int) + (debt b.g + cancelled b : Nat) = after b := by
  obtain ⟨_,_,count,_,_,eq⟩ := h.1.2
  obtain ⟨pos,a,c,last⟩ := h.2.2
  have := (split b).1
  unfold after at *
  exact ⟨by omega,by omega,a,c,by omega,by omega⟩

theorem safe (h : allowed b) : (after b).natAbs < 2^127 := by
  obtain ⟨_,_,pos,neg,_,eq⟩ := progress h
  have hist := h.1.1.2.2.2.1
  have range := limits hist
  have hi : claims b.r ≤ 10^27 := hist.2.2.1
  have lo : deficit b.r ≤ 10^27 := hist.2.2.2.1
  omega

theorem payout (b : Bundle) : whole b * scale + dust b = prior b + credit b ∧ dust b < scale := by
  unfold whole dust
  rw [Nat.mul_comm,Nat.div_add_mod]
  exact ⟨rfl,Nat.mod_lt _ (by decide)⟩

end Program.ReceiptMaterialRightsMath
