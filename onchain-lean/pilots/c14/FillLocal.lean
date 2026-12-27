import Before
import QuoteCall
import Pilot.Fill

/-! Before the first quote the only writes are to the clock, selected lots
and request scratch. The checks preserve the parsed account headers. -/
set_option autoImplicit false
set_option maxRecDepth 8192
set_option maxHeartbeats 2200000
namespace Pilot.FillProof
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.CpiSafe
open LeanSVM.Compiler.CpiClear LeanSVM.Compiler.CpiContract LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeBound LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeEntry
open LeanSVM.Verify.CpiSafePda LeanSVM.Verify.CpiSafeFrame LeanSVM.Verify.CpiSafeRaw
open LeanSVM.Verify.CpiSafeSeeds LeanSVM.Verify.CpiInvokeAuto LeanSVM.Compiler.CompileProofs
open LeanSVM.Verify.CpiInvokeClear LeanSVM.Compiler.RuntimeCpiPrivacy
open Pilot.QuoteGuard Pilot.Fill

theorem byte (a : Ptr) : LocalStep (rawLoadU8 a) :=
  ⟨fun _ _ _ => rfl, fun _ _ _ run => by cases run; exact .refl _⟩
theorem half (a : Ptr) : LocalStep (rawLoadU16 a) :=
  ⟨fun _ _ _ => rfl, fun _ _ _ run => by cases run; exact .refl _⟩
theorem word (a : Ptr) : LocalStep (rawLoadU32 a) :=
  ⟨fun _ _ _ => rfl, fun _ _ _ run => by cases run; exact .refl _⟩
theorem signed (a : Ptr) : LocalStep (AccountView.isSigner a) :=
  (byte _).bind fun _ => pure_step _

theorem clock (s : Ptr) (eq : s = stackCell - 64) : LocalStep (getClock s) := by
  refine ⟨(Before.clock (n := 0) _).quiet, fun u v t run => ?_⟩
  subst s
  have stay (a : Ptr) (b : a.toNat + 8 ≤ ACC_MEM_LO.toNat) (x : SvmState) (v : Ptr) :
      Stays x (x.writeU64 a v) :=
    scratch_rawStore64 (v := v) b x () _ rfl
  unfold getClock sysGetClock at run
  split at run
  · cases run; exact .refl _
  split at run
  · cases run
  cases run
  exact (stay _ (by decide) u _).trans <| (stay _ (by decide) _ _).trans <|
    (stay _ (by decide) _ _).trans <| (stay _ (by decide) _ _).trans (stay _ (by decide) _ _)

theorem copy (d s n : Ptr) (bound : d.toNat + n.toNat ≤ ACC_MEM_LO.toNat) :
    LocalStep (memcpy d s n) := by
  refine ⟨(Before.copy (n := 0) _ _ _).quiet, fun u v t run => ?_⟩
  cases v
  have slots (k : Nat) (x : SvmState) : (sysMemcpy.loop d s n k x).callerSlots = x.callerSlots := by
    induction k generalizing x with
    | zero => rfl
    | succ k ih =>
      simp only [sysMemcpy.loop]
      exact ih _
  refine ⟨(StructUpdateAuto.memcpy_step run).stack, ?_, ?_⟩
  · unfold memcpy at run
    rw [sysMemcpy_eq_loop] at run
    split at run
    · cases run
    cases run
    exact slots _ _
  · intro a high
    have := ACC_MEM_LO.toNat_lt
    exact StructUpdateAuto.memcpy_writesWithin (by omega) _ _ _ run a (by unfold inSpan; omega)

theorem byteStore (a o : Ptr) (v : UInt8) (low : (a + o).toNat + 1 ≤ ACC_MEM_LO.toNat) :
    LocalStep (storeU8 a o v) := ⟨storeU8_quiet _ _ _, scratch_store8 low⟩

local macro "read_step" : tactic =>
  `(tactic| with_reducible first
    | exact byte _
    | exact half _
    | exact word _
    | exact load64 _
    | exact signed _
    | exact key _ _
    | exact need _ _
    | exact pure_step _)

local macro "reads_only" : tactic =>
  `(tactic| repeat' first
    | read_step
    | with_reducible refine LocalStep.bind (by read_step) fun _ => ?_
    | split)

theorem flatLocal (p r : Ptr) : LocalStep (flat p r) := by
  unfold flat check loadU8 loadU32 loadU64
  reads_only

theorem linkedLocal (a b c : Ptr) : LocalStep (linked a b c) := by
  unfold linked check
  iterate 14 with_reducible refine LocalStep.bind (by read_step) fun _ => ?_
  exact flatLocal _ _

theorem bindingLocal (a b c d : Ptr) : LocalStep (binding a b c d) := by
  unfold binding check loadU8 loadU16 loadU32 loadU64
  refine LocalStep.bind (linkedLocal ..) fun _ => ?_
  reads_only

theorem askLocal (a b c d p : Ptr) : LocalStep (ask a b c d p) := by
  unfold ask check loadU8 loadU64
  refine LocalStep.bind (bindingLocal ..) fun _ => ?_
  reads_only

theorem authorizeLocal (a b c : Ptr) : LocalStep (authorize a b c) := by
  unfold authorize check loadU8 loadU16 loadU32 loadU64
  repeat' first
    | read_step
    | with_reducible refine LocalStep.bind (by read_step) fun _ => ?_
    | refine LocalStep.bind (flatLocal ..) fun _ => ?_

theorem chooseLocal (a b c d : Ptr) (eq : c = stackCell - 64) : LocalStep (choose a b c d) := by
  subst c
  simp only [choose, loadU64]
  iterate 3 refine LocalStep.bind (askLocal ..) fun _ => ?_
  repeat' first
    | read_step
    | with_reducible refine LocalStep.bind (by read_step) fun _ => ?_
    | refine LocalStep.bind (store _ _ _ (by decide)) fun _ => ?_
    | (simp only [bind_assoc] <;> split)
    | split

theorem requestLocal (a b leg : Ptr) (room : leg.toNat + 176 ≤ stackCell.toNat) :
    LocalStep (request a b leg) := by
  have top : stackCell.toNat ≤ ACC_MEM_LO.toNat := by decide
  have := ACC_MEM_LO.toNat_lt
  have offset (i : UInt64) (fits : i.toNat ≤ 166) : (leg + i).toNat = leg.toNat + i.toNat := by
    rw [UInt64.toNat_add, Nat.mod_eq_of_lt (by omega)]
  simp only [request, loadU64]
  repeat' first
    | with_reducible refine LocalStep.bind (store _ _ _ ?_) fun _ => ?_
    | with_reducible refine LocalStep.bind (byteStore _ _ _ ?_) fun _ => ?_
    | with_reducible refine LocalStep.bind (copy _ _ _ ?_) fun _ => ?_
    | with_reducible refine LocalStep.bind (load64 _) fun _ => ?_
    | with_reducible refine store _ _ _ ?_
  all_goals rw [offset _ (by decide)]
  all_goals simp only [UInt64.toNat_ofNat] at * <;> omega

end Pilot.FillProof
