import CallStage

set_option autoImplicit false
namespace Pilot.CallProof
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.CpiSafe
open LeanSVM.Compiler.CpiClear LeanSVM.Compiler.CpiContract LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeBound LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeEntry
open LeanSVM.Verify.CpiSafePda LeanSVM.Verify.CpiSafeSpl LeanSVM.Verify.VerifiedCpiHandler
open LeanSVM.Verify.CpiSafeRaw LeanSVM.Verify.CpiSafeSeeds LeanSVM.Compiler.CompileProofs
open Examples.VaultTransfer

def len (s : SvmState) (a : Ptr) : UInt64 := s.readU64 (a + ABI.accDataLenOffset)

private theorem restored {s t : SvmState} {accs : List Ptr}
    (old : Accounts accs s) (slots : t.callerSlots = s.callerSlots)
    (same : ∀ a ∈ accs, len t a = len s a) : Accounts accs t := by
  refine ⟨fun cs h => old.slots cs (slots ▸ h), fun a h => ?_, fun a ha b hb => ?_⟩
  · have first := old.input a h
    obtain ⟨cs, found, high, size⟩ := first.recorded
    refine ⟨first.low, cs, slots ▸ found, high, ?_⟩
    change (len t a).toNat ≤ _
    rw [same a h]
    exact size
  · exact (old.apart a ha b hb).imp id fun ap cs h => ap cs (slots ▸ h)

variable [GuardCode]

private theorem confirmThen {t : SvmState} {a n : Ptr} {k : Unit → SolanaM Unit}
    (next : len t a = n → Same (Seen cpiPriv) (k ()) t) :
    Same (Seen cpiPriv) (Transfer.confirm a n >>= k) t := by
  have q : Quiet (Transfer.confirm a n) :=
    Quiet.bind (loadU64_quiet _) fun x => require_quiet (x == n) _
  refine quiet_bind q fun r v guard _ => ?_
  cases r
  simp [Transfer.confirm, AccountView.dataLen, bind_ok_iff, require_ok_iff] at guard
  rw [guard.2]
  exact next guard.1.symm

private def payment : SplTransferCall (Fin 5) UInt64 Unit where
  tokProg := 4
  src := 0
  mint := 1
  dst := 2
  auth := .signer 3
  amount := fun a _ => a
  decimals := fun _ => 6
  programs := .classic

private def table (a b c d tok : Ptr) : Query.Cursor (Fin 5) :=
  ⟨fun i => match i with
    | ⟨0, _⟩ => a
    | ⟨1, _⟩ => b
    | ⟨2, _⟩ => c
    | ⟨3, _⟩ => d
    | ⟨4, _⟩ => tok, ⟨0,0⟩, 0, ⟨0,0⟩⟩

variable {s t : SvmState} {tok a b c d amount domain : Ptr}

set_option maxHeartbeats 1200000 in
theorem depositSame (old : Accounts [a,b,c,d,tok] s)
    (slots : t.callerSlots = s.callerSlots) (room : Room t) :
    Same (Seen cpiPriv) (Transfer.deposit tok a b c d
      (len s tok) (len s a) (len s b) (len s c) (len s d) amount) t := by
  unfold Transfer.deposit
  refine confirmThen fun ht => confirmThen fun ha => confirmThen fun hb =>
    confirmThen fun hc => confirmThen fun hd => ?_
  have now := restored old slots (by
    intro p mem
    simp only [List.mem_cons, List.not_mem_nil, or_false] at mem
    rcases mem with rfl | rfl | rfl | rfl | rfl <;> assumption)
  have ready : Standing t.stackSp (table a b c d tok) t := ⟨now, rfl⟩
  have fit : MathSpecs.StackRoom t 376 := by
    unfold MathSpecs.StackRoom
    have low := room.1
    have top := room.2
    have upper : stackCell.toNat ≤ STACK_MEM_HI.toNat := by decide
    unfold AllocBound.frameTop callDepthCpi at low
    omega
  have space : AllocBound.frameTop callDepthCpi + splNeed ≤ t.stackSp.toNat := by
    have low := room.1
    unfold splNeed
    omega
  unfold Same
  rw [Examples.CheckedDeposit.checked_eq _ (show MathSpecs.StackRoom
        { t with cpiHandler := guardHandler (Seen cpiPriv) t.cpiHandler } 376 from fit),
      Examples.CheckedDeposit.checked_eq t fit]
  exact spl_guarded (C := Seen cpiPriv) (fun _ _ h => h) payment room.2 space amount ()
    (table a b c d tok) t ready

set_option maxHeartbeats 1200000 in
theorem withdrawSame (old : Accounts [a,b,c,d,tok] s)
    (slots : t.callerSlots = s.callerSlots) (room : Room t) :
    Same (Seen cpiPriv) (Transfer.withdraw tok a b c d
      (len s tok) (len s a) (len s b) (len s c) (len s d) amount domain) t := by
  unfold Transfer.withdraw
  refine confirmThen fun ht => confirmThen fun ha => confirmThen fun hb =>
    confirmThen fun hc => confirmThen fun hd => ?_
  have now := restored old slots (by
    intro p mem
    simp only [List.mem_cons, List.not_mem_nil, or_false] at mem
    rcases mem with rfl | rfl | rfl | rfl | rfl <;> assumption)
  refine quiet_bind (act := loadU16 domain 10) (fun _ _ _ => rfl) fun id u read _ => ?_
  cases read
  refine quiet_bind (act := loadU8 domain 77) (fun _ _ _ => rfl) fun bump v read _ => ?_
  cases read
  exact sendSame (accs := [a,b,c,d,tok]) ⟨now,room.2⟩ room
    (by simp) (by simp) (by simp) (by simp) (by simp)

end Pilot.CallProof

open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "Pilot.CallProof."
