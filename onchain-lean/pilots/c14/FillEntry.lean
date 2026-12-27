import FillWalk

/-! The guard proof checks every serialized stride before deriving access
to the eight CPI accounts. Allow space for all three conditional calls,
even though the selector requests only two. -/
set_option autoImplicit false
set_option maxRecDepth 8192
set_option maxHeartbeats 4600000
namespace Pilot.FillProof
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.CpiSafe
open LeanSVM.Compiler.CpiClear LeanSVM.Compiler.CpiContract LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeBound LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeEntry
open LeanSVM.Verify.CpiSafePda LeanSVM.Verify.CpiSafeFrame LeanSVM.Verify.CpiSafeRaw
open LeanSVM.Verify.CpiSafeSeeds LeanSVM.Verify.CpiInvokeAuto LeanSVM.Compiler.CompileProofs
open LeanSVM.Verify.CpiInvokeClear LeanSVM.Compiler.RuntimeCpiPrivacy
open Pilot.QuoteGuard Pilot.Fill

@[calls_clear_lemma]
theorem entry_guard : RunsSameGuarded (fun _ => Seen cpiPriv) Fill.entry := by
  intro x s contract _ _
  obtain ⟨specs, len, valid, slots⟩ := contract.callerSlotsValid
  rw [contract.ptrEq] at valid slots
  have sp : s.stackSp = stackCell :=
    (congrArg (fun h => h.stackSp) contract.inputRep.2.symm).trans
      (stackStart_of contract.inputRep.2 contract.modelStackStart)
  have records : s.callerSlots = callerSlotsOfSpecs ACC_MEM_LO specs :=
    (congrArg (fun h => h.callerSlots) contract.inputRep.2.symm).trans slots
  change Same (Seen cpiPriv) (Fill.entry ACC_MEM_LO) s
  unfold Fill.entry
  refine quiet_bind (loadU64_quiet _) fun n t read _ => ?_
  obtain ⟨hn, init⟩ := (rawLoadU64_ok_iff ..).mp read
  subst t n
  refine quiet_bind (require_quiet _ _) fun _ t test _ => ?_
  obtain ⟨ok, init⟩ := (require_ok_iff ..).mp test
  subst t
  have count : 38 = specs.length := by
    rw [valid.numAccsEq] at ok
    have h := congrArg UInt64.toNat (beq_iff_eq.mp ok)
    rw [UInt64.toNat_ofNat', Nat.mod_eq_of_lt valid.lenLt64] at h
    exact h.symm
  have p0 := start specs
  refine advance (b := ACC_MEM_LO + 10344) valid count (by decide) p0 rfl fun p1 _ => ?_
  refine advance (b := ACC_MEM_LO + 20768) valid count (by decide) p1 rfl fun p2 _ => ?_
  refine advance (b := ACC_MEM_LO + 31184) valid count (by decide) p2 rfl fun p3 _ => ?_
  refine advance (b := ACC_MEM_LO + 41608) valid count (by decide) p3 rfl fun p4 _ => ?_
  refine advance (b := ACC_MEM_LO + 52000) valid count (by decide) p4 rfl fun p5 _ => ?_
  refine advance (b := ACC_MEM_LO + 62584) valid count (by decide) p5 rfl fun p6 _ => ?_
  refine advance (b := ACC_MEM_LO + 72984) valid count (by decide) p6 rfl fun p7 _ => ?_
  refine advance (b := ACC_MEM_LO + 83400) valid count (by decide) p7 rfl fun p8 _ => ?_
  refine advance (b := ACC_MEM_LO + 93800) valid count (by decide) p8 rfl fun p9 _ => ?_
  refine advance (b := ACC_MEM_LO + 105840) valid count (by decide) p9 rfl fun p10 _ => ?_
  refine advance (b := ACC_MEM_LO + 116304) valid count (by decide) p10 rfl fun p11 _ => ?_
  refine advance (b := ACC_MEM_LO + 126800) valid count (by decide) p11 rfl fun p12 _ => ?_
  refine advance (b := ACC_MEM_LO + 137352) valid count (by decide) p12 rfl fun p13 _ => ?_
  refine advance (b := ACC_MEM_LO + 147880) valid count (by decide) p13 rfl fun p14 _ => ?_
  refine advance (b := ACC_MEM_LO + 158376) valid count (by decide) p14 rfl fun p15 _ => ?_
  refine advance (b := ACC_MEM_LO + 168840) valid count (by decide) p15 rfl fun p16 _ => ?_
  refine advance (b := ACC_MEM_LO + 179216) valid count (by decide) p16 rfl fun p17 h16 => ?_
  refine advance (b := ACC_MEM_LO + 273144) valid count (by decide) p17 rfl fun p18 _ => ?_
  refine advance (b := ACC_MEM_LO + 284104) valid count (by decide) p18 rfl fun p19 h18 => ?_
  refine advance (b := ACC_MEM_LO + 294528) valid count (by decide) p19 rfl fun p20 h19 => ?_
  refine advance (b := ACC_MEM_LO + 305080) valid count (by decide) p20 rfl fun p21 _ => ?_
  refine advance (b := ACC_MEM_LO + 315608) valid count (by decide) p21 rfl fun p22 _ => ?_
  refine advance (b := ACC_MEM_LO + 326104) valid count (by decide) p22 rfl fun p23 _ => ?_
  refine advance (b := ACC_MEM_LO + 336568) valid count (by decide) p23 rfl fun p24 _ => ?_
  refine advance (b := ACC_MEM_LO + 346944) valid count (by decide) p24 rfl fun p25 h24 => ?_
  refine advance (b := ACC_MEM_LO + 440872) valid count (by decide) p25 rfl fun p26 _ => ?_
  refine advance (b := ACC_MEM_LO + 451832) valid count (by decide) p26 rfl fun p27 h26 => ?_
  refine advance (b := ACC_MEM_LO + 462256) valid count (by decide) p27 rfl fun p28 h27 => ?_
  refine advance (b := ACC_MEM_LO + 472808) valid count (by decide) p28 rfl fun p29 _ => ?_
  refine advance (b := ACC_MEM_LO + 483336) valid count (by decide) p29 rfl fun p30 _ => ?_
  refine advance (b := ACC_MEM_LO + 493832) valid count (by decide) p30 rfl fun p31 _ => ?_
  refine advance (b := ACC_MEM_LO + 504296) valid count (by decide) p31 rfl fun p32 _ => ?_
  refine advance (b := ACC_MEM_LO + 515256) valid count (by decide) p32 rfl fun p33 h32 => ?_
  refine advance (b := ACC_MEM_LO + 525680) valid count (by decide) p33 rfl fun p34 h33 => ?_
  refine advance (b := ACC_MEM_LO + 540416) valid count (by decide) p34 rfl fun p35 _ => ?_
  refine advance (b := ACC_MEM_LO + 555152) valid count (by decide) p35 rfl fun p36 _ => ?_
  refine advance (b := ACC_MEM_LO + 569888) valid count (by decide) p36 rfl fun p37 _ => ?_
  refine advance (b := ACC_MEM_LO + 584624) valid count (by decide) p37 rfl fun _ _ => ?_
  have h : Holds passed s := by
    apply assembled valid records sp
    intro a ha
    simp only [passed, List.mem_cons, List.not_mem_nil, or_false] at ha
    rcases ha with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> assumption
  refine local_step h (load64 _) fun _ t h1 s1 => ?_
  refine local_step h1 (need _ _) fun _ u h2 s2 => ?_
  refine quiet_bind (stackAlloc_quiet _) fun ctx v alloc _ => ?_
  obtain ⟨hp, rfl⟩ := (stackAlloc_ok_iff ..).mp alloc
  have eq : ctx = stackCell - 64 := by rw [hp, s2, s1, sp]; rfl
  have current : Holds passed {u with stackSp := ctx} :=
    h2.of_same (fun _ _ => rfl) rfl (show ctx.toNat ≤ stackCell.toNat by rw [eq]; decide)
  refine local_step current (clock _ eq) fun _ v h3 s3 => ?_
  refine local_step h3 (need _ _) fun _ w h4 s4 => ?_
  refine local_step h4 (authorizeLocal ..) fun _ y h5 s5 => ?_
  refine local_step h5 (chooseLocal _ _ _ _ eq) fun _ z h6 s6 => ?_
  refine local_step h6 (load64 _) fun _ r h7 s7 => ?_
  have room : AllocBound.frameTop callDepthCpi + 1704 ≤ r.stackSp.toNat := by
    rw [s7, s6, s5, s4, s3]
    change _ ≤ ctx.toNat
    rw [eq]; decide
  refine local_step h7 (load64 _) fun _ ao ah as => ?_
  refine quoteStep ah (by decide) (by decide) (by decide) (by rw [as]; omega) fun a ha sa => ?_
  rw [as] at sa
  refine local_step ha (load64 _) fun _ bo bh bs => ?_
  refine quoteStep bh (by decide) (by decide) (by decide) (by rw [bs]; omega) fun b hb sb => ?_
  rw [bs] at sb
  refine local_step hb (load64 _) fun _ co ch cs => ?_
  refine quoteStep ch (by decide) (by decide) (by decide) (by rw [cs]; omega) fun c hc sc => ?_
  exact same_blind (quiet_blind (commitQuiet _ _ _ _ _)) _

end Pilot.FillProof

open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "Pilot.FillProof."
