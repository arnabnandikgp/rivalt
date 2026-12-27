import FillAllocation

/-! The financial conclusion applies to the actual successful modeled run.
Authorization and selection refer to the state just after getClock. -/
set_option autoImplicit false
set_option maxRecDepth 8192
set_option maxHeartbeats 2700000
namespace Pilot.FillPolicy
open LeanSVM LeanSVM.Verify Pilot.Fill
open LeanSVM.Svm LeanSVM.Compiler
open LeanSVM.Compiler.ExecutionContract LeanSVM.Compiler.ProgramRefinement
open LeanSVM.Compiler.LowerObservation LeanSVM.SBPF.AssembleSound

def Authorized (u : SvmState) (input ix ctx kind : Ptr) : Prop :=
  let tag := u.readU64 (ix + 0)
  (kind = 0 ∧ tag = 0xc224207d7fa51823 ∨ kind = 1 ∧ tag = 0x1756ed8c79510ef6) ∧
    AccountView.isSigner (input + 8) u = .ok true u ∧
    pubkeyEq (input + 16) (input + 93888 + 42) u = .ok true u ∧
    u.readU64 (ix + 48) = 2 ∧ u.readU32 (ix + 120) = 3 ∧
    u.readU64 (ix + 72) = u.readU64 (input + 93888 + 101) ∧
    u.readU64 (ix + 96) = u.readU64 (input + 105928 + 116) ∧
    u.readU64 (ctx + 0) < u.readU64 (ix + 104) ∧ u.readU64 (ctx + 32) < u.readU64 (ix + 112)

local macro "read_one " h:ident : tactic =>
  `(tactic|
    (have rr := (bind_ok_iff ..).mp $h; clear $h; obtain ⟨val, st, rd, $h⟩ := rr
     first
       | rw [loadU64_ok_iff] at rd
       | rw [loadU32_ok_iff] at rd
       | rw [loadU16_ok_iff] at rd
       | rw [loadU8_ok_iff] at rd
       | rw [pubkeyEq_ok_iff] at rd
       | rw [require_ok_iff] at rd
       | (unfold Input.numAccounts at rd; rw [rawLoadU64_ok_iff] at rd)
     obtain ⟨_, eq⟩ := rd
     subst st
     try subst val))

local macro "checked " h:ident " as " cond:ident : tactic =>
  `(tactic|
    (have rr := (bind_ok_iff ..).mp $h; clear $h; obtain ⟨_, st, rd, $h⟩ := rr
     obtain ⟨$cond, es⟩ := (require_ok_iff ..).mp rd
     subst st))

theorem authorizedResult {s t : SvmState} {p ix ctx k : Ptr}
    (h : authorize p ix ctx s = .ok k t) : t = s ∧ Authorized s p ix ctx k := by
  unfold authorize check at h
  read_one h
  checked h as tag
  obtain ⟨b,u,signer,h⟩ := (bind_ok_iff ..).mp h
  have eq : u = s := by cases signer; rfl
  subst u
  checked h as signed
  subst b
  obtain ⟨b,u,key,h⟩ := (bind_ok_iff ..).mp h
  have eq := ((pubkeyEq_ok_iff ..).mp key).2
  subst u
  checked h as owner
  subst b
  iterate 8 read_one h
  iterate 4 read_one h
  iterate 4 read_one h
  checked h as amounts
  iterate 8 read_one h
  checked h as seq
  iterate 4 read_one h
  checked h as expiry
  iterate 10 read_one h
  iterate 3 read_one h
  obtain ⟨_,u,flat_,h⟩ := (bind_ok_iff ..).mp h
  have eq := flatRead _ _ flat_
  subst u
  obtain ⟨ek,et⟩ := (pure_ok_iff ..).mp h
  simp only [Bool.and_eq_true, beq_iff_eq, decide_eq_true_eq] at amounts seq expiry
  refine ⟨et, ?_, signer, key, amounts.1.2, amounts.2, seq.1.1.1, seq.2, expiry⟩
  simp only [Bool.or_eq_true, beq_iff_eq] at tag
  rw [ek]
  split
  · rename_i yes
    exact .inr ⟨rfl, beq_iff_eq.mp yes⟩
  · rename_i no
    exact .inl ⟨rfl, tag.resolve_left (fun e => no (beq_iff_eq.mpr e))⟩

def Accepted (s : SvmState) : Prop :=
  let input := ACC_MEM_LO
  let ix := input + 584632
  s.readU64 input = 38 ∧ s.readU64 (input + 584624) = 256 ∧
    ∃ ctx v u k g t,
      stackAlloc 64 s = .ok ctx v ∧ getClock ctx v = .ok 0 u ∧
      authorize input ix ctx u = .ok k u ∧ Authorized u input ix ctx k ∧
      choose input ix ctx k u = .ok g t ∧ Chosen u t input ix ctx k g

theorem sourceResult {s z : SvmState} (h : entry ACC_MEM_LO s = .ok () z) : Accepted s := by
  unfold entry check at h
  read_one h
  checked h as count
  iterate 38
    (have rr := (bind_ok_iff ..).mp h; clear h; obtain ⟨_, st, read, h⟩ := rr
     have eq := sizeRead _ _ read; subst st)
  read_one h
  checked h as len
  obtain ⟨ctx,v,alloc,h⟩ := (bind_ok_iff ..).mp h
  obtain ⟨rc,u,clock,h⟩ := (bind_ok_iff ..).mp h
  checked h as success
  have eq := beq_iff_eq.mp success
  subst rc
  obtain ⟨k,w,auth,h⟩ := (bind_ok_iff ..).mp h
  obtain ⟨eq,ok⟩ := authorizedResult auth
  subst w
  obtain ⟨g,t,sel,_⟩ := (bind_ok_iff ..).mp h
  exact ⟨beq_iff_eq.mp count, beq_iff_eq.mp len, ctx,v,u,k,g,t,alloc,clock,auth,ok,sel,chooseResult sel⟩

def Outcome (s : SvmState) (z : Output) : Prop :=
  Accepted s ∧ ∃ post, entry ACC_MEM_LO s = .ok () post ∧
    AccMemEq (machineSvmState z) post ∧ z.finalHost.cpiCalls = post.cpiCalls ∧
    z.finalHost.returnData = post.returnData ∧
    z.finalHost.returnDataProgramId = post.returnDataProgramId ∧ z.finalHost.logs = post.logs

theorem machine {so : ByteArray} (elf : CertifiedElf so entry) (outputs : CertifiedOutputs so entry)
    {c metas signers data progId cpi linked returns z}
    (ran : ElfRan so c metas signers data progId cpi linked returns z) :
    Outcome (instrStart c metas signers data progId cpi linked returns) z := by
  let s := instrStart c metas signers data progId cpi linked returns
  cases h : entry ACC_MEM_LO s with
  | err code post => exact (elf.err _ _ _ _ _ _ _ _ _ _ _ ran.solana h ran.runs ran.succeeded).elim
  | ok result post =>
    cases result
    obtain ⟨out, halts, _, agree⟩ := outputs _ _ _ _ _ _ _ _ _ ran.solana h
    rw [rawMachineHalts_deterministic _ _ _ _ _ ran.runs halts]
    exact ⟨sourceResult h, post, h, agree⟩

end Pilot.FillPolicy

open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "Pilot.FillPolicy."
