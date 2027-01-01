import FlatDefaultRule
import WideValue
import SweepFeesMath

namespace Program.FlatDefaultScale
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open WideValue (join)
open FlatDefaultPlan (limb top middle bottom whole fraction)
open FlatDefaultRule (scale cap)
open SweepFeesMath (plus minus)
variable {x y p : Ptr}

theorem limited :
    FlatDefaultPlan.limited x y = true ↔ join x y ≤ cap*scale := by
  have := x.toNat_lt
  simp only [FlatDefaultPlan.limited,join,Bool.or_eq_true,Bool.and_eq_true,beq_iff_eq,
    decide_eq_true_eq,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,← UInt64.toNat_inj,
    show (54210108:Ptr).toNat = 54210108 by rfl,
    show (11515845246265065472:Ptr).toNat = 11515845246265065472 by rfl]
  unfold cap scale
  omega

theorem high (small : join x y ≤ cap*scale) :
    (top x y).toNat = y.toNat*1048576 + x.toNat/17592186044416 := by
  have := x.toNat_lt
  unfold cap scale join at small
  rw [top,UInt64.toNat_add,UInt64.toNat_mul,UInt64.toNat_div,
    show (1048576:Ptr).toNat = 1048576 by rfl,
    show (17592186044416:Ptr).toNat = 17592186044416 by rfl]
  omega

theorem extend (x y : Ptr) (bound : y.toNat < 4194304) :
    (x % FlatDefaultPlan.scale * limb + y).toNat = x.toNat % scale * 4194304 + y.toNat := by
  rw [UInt64.toNat_add,UInt64.toNat_mul,UInt64.toNat_mod,
    show FlatDefaultPlan.scale.toNat = scale by rfl,show limb.toNat = 4194304 by rfl]
  unfold scale
  omega

theorem next (x y : Ptr) :
    (middle x y).toNat = (top x y).toNat % scale * 4194304 + x.toNat / 4194304 % 4194304 := by
  rw [middle,extend,UInt64.toNat_mod,UInt64.toNat_div,show limb.toNat = 4194304 by rfl]
  rw [UInt64.toNat_mod,show limb.toNat = 4194304 by rfl]
  omega

theorem last (x y : Ptr) :
    (bottom x y).toNat = (middle x y).toNat % scale * 4194304 + x.toNat % 4194304 := by
  rw [bottom,extend,UInt64.toNat_mod,show limb.toNat = 4194304 by rfl]
  rw [UInt64.toNat_mod,show limb.toNat = 4194304 by rfl]
  omega

theorem digits (small : join x y ≤ cap*scale) :
    ((top x y).toNat / scale * 4194304 + (middle x y).toNat / scale) * 4194304 +
      (bottom x y).toNat / scale = join x y / scale ∧
    (bottom x y).toNat % scale = join x y % scale := by
  have h := high small
  have m := next x y
  have l := last x y
  have eq : x.toNat / 4194304 / 4194304 = x.toNat / 17592186044416 := by rw [Nat.div_div_eq_div_mul]
  unfold scale at *
  unfold join
  omega

theorem divide (small : join x y ≤ cap*scale) :
    (whole x y).toNat = join x y / scale ∧ (fraction x y).toNat = join x y % scale := by
  obtain ⟨d,r⟩ := digits small
  simp only [whole,fraction,UInt64.toNat_add,UInt64.toNat_mul,UInt64.toNat_div,
    UInt64.toNat_mod,show limb.toNat = 4194304 by rfl,show FlatDefaultPlan.scale.toNat = scale by rfl]
  refine ⟨?_,r⟩
  unfold cap scale at *
  omega

theorem draw (small : join x y ≤ cap*scale) :
    (FlatDefaultPlan.draw x y).toNat = (join x y + (scale-1))/scale := by
  obtain ⟨d,r⟩ := divide small
  simp only [FlatDefaultPlan.draw,beq_iff_eq,← UInt64.toNat_inj,UInt64.toNat_zero,UInt64.toNat_add,d,r]
  unfold cap scale at *
  split <;> simp only [UInt64.toNat_zero,UInt64.toNat_one] <;> omega

theorem owed (small : join x y ≤ cap*scale) (bound : p.toNat < scale) :
    (FlatDefaultPlan.owed x y p).toNat =
      p.toNat + (join x y + (scale-1))/scale*scale - join x y := by
  obtain ⟨_,r⟩ := divide small
  simp only [FlatDefaultPlan.owed,beq_iff_eq,← UInt64.toNat_inj,UInt64.toNat_zero,r]
  have low : (fraction x y).toNat ≤ FlatDefaultPlan.scale.toNat := by
    rw [r,show FlatDefaultPlan.scale.toNat = scale by rfl]
    exact Nat.le_of_lt (Nat.mod_lt _ (by decide))
  split <;> simp only [UInt64.toNat_add,minus low,r,UInt64.toNat_zero,
    show FlatDefaultPlan.scale.toNat = scale by rfl] <;> unfold scale at * <;> omega

end Program.FlatDefaultScale
