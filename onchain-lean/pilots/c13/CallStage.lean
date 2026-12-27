import Pilot.Transfer
import Examples.VaultTransferProof
import LeanSVM.Verify.StructUpdateAuto

set_option autoImplicit false
namespace Pilot.CallProof
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.CpiSafe
open LeanSVM.Compiler.CpiClear LeanSVM.Compiler.CpiContract LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeBound LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeEntry
open LeanSVM.Verify.CpiSafePda LeanSVM.Verify.CpiSafeSpl LeanSVM.Verify.VerifiedCpiHandler
open LeanSVM.Verify.CpiSafeRaw LeanSVM.Verify.CpiSafeSeeds LeanSVM.Compiler.CompileProofs
open Examples.VaultTransfer

/-- A single call may use at most 472 bytes below the current stack pointer. -/
def Room (s : SvmState) : Prop :=
  AllocBound.frameTop callDepthCpi + 472 ≤ s.stackSp.toNat ∧ s.stackSp.toNat ≤ stackCell.toNat

private theorem stageQuiet (p a b c d cfg : Ptr) : Quiet (stage p a b c d cfg) := by
  unfold stage CPI.writePdaSignerSeeds4
  repeat' refine Quiet.bind (storeU64_quiet _ _ _) fun _ => ?_
  exact Quiet.pure _

set_option maxHeartbeats 1200000 in
private theorem issueSame [GuardCode] {accs : List AccountView} {t : SvmState}
    {tok a b c d amount p : Ptr}
    (now : Holds accs t) (ht : tok ∈ accs) (ha : a ∈ accs) (hb : b ∈ accs) (hc : c ∈ accs) (hd : d ∈ accs)
    (r0 : t.readU64 (p + 0) = a) (r1 : t.readU64 (p + 8) = b)
    (r2 : t.readU64 (p + 16) = c) (r3 : t.readU64 (p + 24) = d)
    (lo : AllocBound.frameTop callDepthCpi + 344 ≤ t.stackSp.toNat)
    (nz : (p + 112 == 0) = false)
    (visible : SeedsKept t.stackSp t.mem (p + 112) 1) :
    Same (Seen cpiPriv) (Transfer.signedIssue tok a b c d amount 6 (p + 112)) t := by
  have eq : Transfer.signedIssue tok a b c d amount 6 (p + 112) =
      issue tok a b c d amount 6 (p + 112) := by
    unfold Transfer.signedIssue issue
    rw [nz]
    rfl
  rw [eq]
  have h := exec_same (C := Seen cpiPriv) (amount := amount) (decimals := 6) (fun _ _ h => h)
    now ht ha hb hc hd r0 r1 r2 r3 lo (signers := p + 112) (by rw [nz]; exact visible)
  unfold Same
  rw [issue_eq { t with cpiHandler := guardHandler (Seen cpiPriv) t.cpiHandler } p tok a b c d amount
      (p + 112) r0 r1 r2 r3, issue_eq t p tok a b c d amount (p + 112) r0 r1 r2 r3]
  exact h

def send (tok a b c d amount cfg : Ptr) : SolanaM Unit := do
  let p ← stackAlloc 128
  let _ ← stage p a b c d cfg
  Transfer.signedIssue tok a b c d amount 6 (p + 112)

set_option maxHeartbeats 1200000 in
theorem sendSame [GuardCode] {accs : List AccountView} {s : SvmState} {tok a b c d amount cfg : Ptr}
    (holds : Holds accs s) (room : Room s)
    (ht : tok ∈ accs) (ha : a ∈ accs) (hb : b ∈ accs) (hc : c ∈ accs) (hd : d ∈ accs) :
    Same (Seen cpiPriv) (send tok a b c d amount cfg) s := by
  unfold send
  refine quiet_bind (stackAlloc_quiet _) fun p u run _ => ?_
  obtain ⟨hp, rfl⟩ := (stackAlloc_ok_iff ..).mp run
  obtain ⟨low, high⟩ := room
  change p = s.stackSp - 128 at hp
  have k : (128 : UInt64).toNat = 128 := rfl
  have loc : p.toNat = s.stackSp.toNat - 128 := by
    have enough : (128 : UInt64) ≤ s.stackSp := UInt64.le_iff_toNat_le.mpr (by rw [k]; omega)
    rw [hp, UInt64.toNat_sub_of_le _ _ enough, k]
  have cell : stackCell.toNat < 2^64 := by decide
  have fit : p.toNat + 128 ≤ 2 ^ 64 := by omega
  have top : p.toNat + 128 ≤ stackCell.toNat := by omega
  have lo : AllocBound.frameTop callDepthCpi + 344 ≤ p.toNat := by omega
  have nz : (p + 112 == 0) = false := by
    have q : (p + 112).toNat = p.toNat + 112 := u64_add_ofNat_toNat_noWrap (k := 112) (by omega)
    simp only [beq_eq_false_iff_ne, ne_eq]
    intro bad
    rw [bad, UInt64.toNat_zero] at q
    omega
  refine quiet_bind (stageQuiet _ _ _ _ _ _) fun group t written _ => ?_
  rw [stage_eq] at written
  obtain ⟨rfl, rfl⟩ := SvmStep.ok.inj written
  let u := { s with stackSp := p }
  let t := staged u p a b c d cfg
  obtain ⟨r0, r1, r2, r3⟩ := stage_reads u p a b c d cfg fit
  obtain ⟨stack, slots, -⟩ := stage_meta u p a b c d cfg
  have stack' : t.stackSp = p := stack
  have now : Holds accs t := by
    refine holds.of_same (fun x hx => stage_out u p a b c d cfg fit x ?_) slots ?_
    · have : stackCell.toNat ≤ ACC_MEM_LO.toNat := by decide
      omega
    · rw [stack']
      omega
  exact issueSame now ht ha hb hc hd r0 r1 r2 r3 (by rw [stack']; exact lo) nz (by
    rw [stack']
    exact kept u p a b c d cfg (Nat.le_trans (Nat.le_add_right _ _) lo) top)

end Pilot.CallProof

open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "Pilot.CallProof."
