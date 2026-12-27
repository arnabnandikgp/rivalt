import QuoteFrame

/-! All branches of the selector use only the 88-byte result frame. -/
set_option autoImplicit false
namespace Pilot.QuoteGuard
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.CpiSafe
open LeanSVM.Compiler.CpiClear LeanSVM.Compiler.CpiContract LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeBound LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeEntry
open LeanSVM.Verify.CpiSafePda LeanSVM.Verify.CpiSafeFrame LeanSVM.Verify.CpiSafeRaw
open LeanSVM.Verify.CpiSafeSeeds LeanSVM.Verify.CpiInvokeAuto LeanSVM.Compiler.CompileProofs

private theorem read (p o : Ptr) : LocalStep (loadU64 p o) := load64 _

private theorem branches {α : Type} (cond : Prop) [Decidable cond] {a b : SolanaM α}
    (t : LocalStep a) (f : LocalStep b) : LocalStep (if cond then a else b) := by
  split <;> assumption

theorem at_word {out : Ptr} (low : out.toNat + 88 ≤ ACC_MEM_LO.toNat)
    (i : UInt64) (small : i.toNat ≤ 80) : (out + i).toNat + 8 ≤ ACC_MEM_LO.toNat := by
  have := ACC_MEM_LO.toNat_lt
  rw [UInt64.toNat_add, Nat.mod_eq_of_lt (by omega)]
  omega

set_option maxHeartbeats 1800000 in
theorem consider (row out x y z : Ptr) (low : out.toNat + 88 ≤ ACC_MEM_LO.toNat) :
    LocalStep (Select.consider row out x y z) := by
  unfold Select.consider
  with_reducible repeat' first
    | exact pure_step _
    | exact need _ _
    | exact store _ _ _ (at_word low _ (by decide))
    | exact read _ _
    | refine LocalStep.bind ?_ (fun _ => ?_)
    | refine branches _ ?_ ?_
    | dsimp only

set_option maxHeartbeats 1200000 in
theorem plan (row out : Ptr) (low : out.toNat + 88 ≤ ACC_MEM_LO.toNat) :
    LocalStep (Select.plan row out) := by
  unfold Select.plan
  with_reducible repeat' first
    | exact pure_step _
    | exact need _ _
    | exact store _ _ _ (at_word low _ (by decide))
    | exact read _ _
    | exact consider _ _ _ _ _ low
    | refine LocalStep.bind ?_ (fun _ => ?_)
    | refine branches _ ?_ ?_
    | dsimp only

end Pilot.QuoteGuard
