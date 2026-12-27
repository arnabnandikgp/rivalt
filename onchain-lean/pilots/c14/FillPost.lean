import FillLocal

/-! The post-quote path contains no more CPIs. All account writes and
binary events are independent of the CPI handler and caller slots. -/
set_option autoImplicit false
set_option maxRecDepth 8192
set_option maxHeartbeats 5200000
namespace Pilot.FillProof
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.CpiSafe
open LeanSVM.Compiler.CpiClear LeanSVM.Compiler.CpiContract LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeBound LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeEntry
open LeanSVM.Verify.CpiSafePda LeanSVM.Verify.CpiSafeFrame LeanSVM.Verify.CpiSafeRaw
open LeanSVM.Verify.CpiSafeSeeds LeanSVM.Verify.CpiInvokeAuto LeanSVM.Compiler.CompileProofs
open LeanSVM.Verify.CpiInvokeClear LeanSVM.Compiler.RuntimeCpiPrivacy
open Pilot.QuoteGuard Pilot.Fill

open Pilot.Before

local macro "finish_steps" : tactic =>
  `(tactic| repeat' first
    | simple_action
    | with_reducible refine zeroBind (by simple_action) fun _ => ?_
    | with_reducible refine stepBind (alloc _) (by decide) fun _ => ?_)

theorem insertStep (a b c d e : Ptr) : Step 184 (Fill.insert a b c d e) := by
  simp only [Fill.insert, check, send, loadU8, loadU16, loadU32, loadU64, storeU8, storeU32, storeU64, storeU16]
  finish_steps

theorem fillStep (a b : Ptr) : Step 160 (fill a b) := by
  simp only [fill, send, loadU64, storeU8, storeU32, storeU64]
  finish_steps

theorem makerStep (a : Ptr) : Step 160 (maker a) := by
  simp only [maker, loadU64, storeU64]
  finish_steps
  exact fillStep _ _

theorem sourceStep (a b c : Ptr) : Step 0 (source a b c) := by
  simp only [source, loadU32, loadU64, storeU8, storeU32, storeU64]
  finish_steps

theorem legStep (a b c d e : Ptr) : Step 0 (leg a b c d e) := by
  simp only [leg, loadU32, loadU64, storeU32, storeU64]
  finish_steps

theorem authorizedStep (a b c : Ptr) : Step 360 (authorized a b c) := by
  simp only [authorized, send, storeU8, storeU32, storeU64]
  refine stepBind (alloc 360) (by decide) fun _ => ?_
  repeat' first
    | simple_action
    | with_reducible refine zeroBind (by simple_action) fun _ => ?_
    | with_reducible refine zeroBind (sourceStep _ _ _) fun _ => ?_

theorem routeStep (a b c d e : Ptr) : Step 392 (route a b c d e) := by
  simp only [route, send, loadU64, storeU8, storeU32, storeU64]
  refine stepBind (alloc 392) (by decide) fun _ => ?_
  repeat' first
    | simple_action
    | with_reducible refine zeroBind (by simple_action) fun _ => ?_
    | with_reducible refine zeroBind (legStep _ _ _ _ _) fun _ => ?_

theorem branchQuiet {p : Prop} [Decidable p] {x y : SolanaM Unit} (l : Quiet x) (r : Quiet y) :
    Quiet (if p then x else y) := by split <;> assumption

theorem commitQuiet (a b c d e : Ptr) : Quiet (commit a b c d e) := by
  simp only [commit, loadU64]
  repeat' first
    | with_reducible exact (insertStep _ _ _ _ _).quiet
    | with_reducible exact (makerStep _).quiet
    | with_reducible exact (fillStep _ _).quiet
    | with_reducible exact (authorizedStep _ _ _).quiet
    | with_reducible exact (routeStep _ _ _ _ _).quiet
    | with_reducible exact (Before.add (n := 0) _ _).quiet
    | with_reducible exact storeU64_quiet _ _ _
    | with_reducible exact loadU64_quiet _
    | with_reducible exact Quiet.pure _
    | with_reducible refine Quiet.bind ?_ (fun _ => ?_)
    | with_reducible refine branchQuiet ?_ ?_

end Pilot.FillProof
