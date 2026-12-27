import ParseNine
import LeanSVM.Verify.CpiSafeAttr

/-! The validated first nine slots anchor both transfer branches. The larger
budget covers a 176-byte context and two walks of up to sixteen slots. -/
set_option maxHeartbeats 2400000
set_option maxRecDepth 8192
set_option autoImplicit false
namespace Pilot.RouteProof
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.CpiSafe
open LeanSVM.Compiler.CpiClear LeanSVM.Compiler.CpiContract LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeBound LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeEntry
open LeanSVM.Verify.CpiSafePda LeanSVM.Verify.CpiSafeSpl LeanSVM.Verify.VerifiedCpiHandler
open LeanSVM.Verify.CpiSafeRaw LeanSVM.Verify.CpiSafeSeeds LeanSVM.Compiler.CompileProofs
open Pilot.Before Pilot.CallProof Pilot.Visits

theorem beginRoute [GuardCode] {m : SolanaM Unit} {s : SvmState}
    (sp : s.stackSp = stackCell) (proof : Route s 9000 m) : Same (Seen cpiPriv) m s :=
  proof s rfl (by rw [sp]; decide) (by rw [sp]; decide)

theorem eventRecord (a b c d : Ptr) : Step 0 (EventCustody.record a b c d) := recordStep a b c d
theorem eventClassic (a b c d : Ptr) : Step 0 (EventCustody.classic a b c d) := classicStep a b c d
theorem eventKey (a b : Ptr) : Step 0 (EventCustody.copyKey a b) := keyStep a b

local macro "walk_route" : tactic =>
  `(tactic| repeat first
    | (with_reducible refine pass (by simple_action) fun _ => ?_)
    | (with_reducible refine pass (recordStep _ _ _ _) fun _ => ?_)
    | (with_reducible refine pass (classicStep _ _ _ _) fun _ => ?_)
    | (with_reducible refine pass (keyStep _ _) fun _ => ?_)
    | (with_reducible refine pass (eventRecord _ _ _ _) fun _ => ?_)
    | (with_reducible refine pass (eventClassic _ _ _ _) fun _ => ?_)
    | (with_reducible refine pass (eventKey _ _) fun _ => ?_)
    | (with_reducible refine pass (collectStep _ _ _ _) fun _ => ?_)
    | (with_reducible refine advance (alloc _) (by decide) fun _ => ?_)
    | (with_reducible refine advance (eventCollectStep _ _ _ _) (by decide) fun _ => ?_))

local macro "quiet_end" : tactic =>
  `(tactic|
    (intro _
     apply Step.quiet (n := 200)
     repeat' first
       | simple_action
       | (refine zeroBind (by simple_action) fun _ => ?_)
       | (exact movementStep _ _ _ _ _)))

@[calls_clear_lemma]
theorem custody_calls : RunsSameGuarded (fun _ => Seen cpiPriv) Custody.entry := by
  intro x s contract _ _
  obtain ⟨specs, ixLen, valid, slots⟩ := contract.callerSlotsValid
  rw [contract.ptrEq] at valid slots
  have sp : s.stackSp = stackCell :=
    (congrArg (fun h => h.stackSp) contract.inputRep.2.symm).trans
      (stackStart_of contract.inputRep.2 contract.modelStackStart)
  have records : s.callerSlots = callerSlotsOfSpecs ACC_MEM_LO specs :=
    (congrArg (fun h => h.callerSlots) contract.inputRep.2.symm).trans slots
  change Same (Seen cpiPriv) (Custody.entry ACC_MEM_LO) s
  unfold Custody.entry
  refine quiet_bind (loadU64_quiet _) fun _ t read _ => ?_
  cases read
  refine quiet_bind (require_quiet _ _) fun _ t ok _ => ?_
  obtain ⟨eq, rfl⟩ := (require_ok_iff ..).mp ok
  have enough : 9 ≤ specs.length := by
    simp only [Bool.and_eq_true, decide_eq_true_eq, valid.numAccsEq] at eq
    have ge : (9 : UInt64) ≤ UInt64.ofNat specs.length := eq.1
    rw [UInt64.le_iff_toNat_le, UInt64.toNat_ofNat', Nat.mod_eq_of_lt valid.lenLt64] at ge
    exact ge
  refine quiet_bind (parse (n := 0) _).quiet fun a t run _ => ?_
  rw [parseNine valid enough] at run
  cases run
  refine freshBind (i := 0) valid (by omega) fun owner => ?_
  refine freshBind (i := 4) valid (by omega) fun mint => ?_
  refine freshBind (i := 5) valid (by omega) fun auth => ?_
  refine freshBind (i := 6) valid (by omega) fun vault => ?_
  refine freshBind (i := 7) valid (by omega) fun wallet => ?_
  refine freshBind (i := 8) valid (by omega) fun token => ?_
  have dep := accounts valid records wallet mint vault owner token
  have wd := accounts valid records vault mint wallet auth token
  iterate 6 refine snapshot ?_
  refine beginRoute sp ?_
  simp only [Custody.check, loadU64, loadU32, loadU16, loadU8, storeU64]
  walk_route
  split
  · walk_route
    refine Pilot.RouteProof.tail (withdraw wd) ?_
    quiet_end
  · walk_route
    refine Pilot.RouteProof.tail (deposit dep) ?_
    quiet_end

@[calls_clear_lemma]
theorem event_custody_calls : RunsSameGuarded (fun _ => Seen cpiPriv) EventCustody.entry := by
  intro x s contract _ _
  obtain ⟨specs, ixLen, valid, slots⟩ := contract.callerSlotsValid
  rw [contract.ptrEq] at valid slots
  have sp : s.stackSp = stackCell :=
    (congrArg (fun h => h.stackSp) contract.inputRep.2.symm).trans
      (stackStart_of contract.inputRep.2 contract.modelStackStart)
  have records : s.callerSlots = callerSlotsOfSpecs ACC_MEM_LO specs :=
    (congrArg (fun h => h.callerSlots) contract.inputRep.2.symm).trans slots
  change Same (Seen cpiPriv) (EventCustody.entry ACC_MEM_LO) s
  unfold EventCustody.entry
  refine quiet_bind (loadU64_quiet _) fun _ t read _ => ?_
  cases read
  refine quiet_bind (require_quiet _ _) fun _ t ok _ => ?_
  obtain ⟨eq, rfl⟩ := (require_ok_iff ..).mp ok
  have enough : 9 ≤ specs.length := by
    simp only [Bool.and_eq_true, decide_eq_true_eq, valid.numAccsEq] at eq
    have ge : (9 : UInt64) ≤ UInt64.ofNat specs.length := eq.1
    rw [UInt64.le_iff_toNat_le, UInt64.toNat_ofNat', Nat.mod_eq_of_lt valid.lenLt64] at ge
    exact ge
  refine quiet_bind (parse (n := 0) _).quiet fun a t run _ => ?_
  rw [parseNine valid enough] at run
  cases run
  refine freshBind (i := 0) valid (by omega) fun owner => ?_
  refine freshBind (i := 4) valid (by omega) fun mint => ?_
  refine freshBind (i := 5) valid (by omega) fun auth => ?_
  refine freshBind (i := 6) valid (by omega) fun vault => ?_
  refine freshBind (i := 7) valid (by omega) fun wallet => ?_
  refine freshBind (i := 8) valid (by omega) fun token => ?_
  have dep := accounts valid records wallet mint vault owner token
  have wd := accounts valid records vault mint wallet auth token
  iterate 6 refine snapshot ?_
  refine beginRoute sp ?_
  simp only [EventCustody.check, loadU64, loadU32, loadU16, loadU8, storeU8, storeU64]
  walk_route
  split
  · walk_route
    refine Pilot.RouteProof.tail (withdraw wd) ?_
    quiet_end
  · walk_route
    refine Pilot.RouteProof.tail (deposit dep) ?_
    quiet_end

end Pilot.RouteProof

open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "Pilot.RouteProof."
