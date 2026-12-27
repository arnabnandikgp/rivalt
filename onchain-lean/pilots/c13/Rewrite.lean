import EntryProofs
import Examples.VaultTransferSigner

/-! Check the changed operations independently of the compiler replay. -/
set_option autoImplicit false
namespace Pilot.Rewrite
open LeanSVM LeanSVM.Verify Pilot.CallProof

theorem regularRecord : Custody.marketRecord = Custody.record := rfl
theorem eventRecord : EventCustody.marketRecord = Custody.record := rfl
theorem regularCursor : Custody.step = AccountView.nextCursor := rfl
theorem eventCursor : EventCustody.step = AccountView.nextCursor := rfl
theorem regularCopy : Custody.copyKey = pubkeyCopy := rfl
theorem eventCopy : EventCustody.copyKey = pubkeyCopy := rfl

theorem unchanged (s : SvmState) (a : Ptr) :
    Transfer.confirm a (len s a) s = .ok () s := by
  simp [Transfer.confirm, AccountView.dataLen, bind_ok_iff, require_ok_iff, len]

theorem changed (s : SvmState) (a n : Ptr) (h : len s a ≠ n) :
    Transfer.confirm a n s = .err Err.invalidAccountData s := by
  change SolanaM.require (len s a == n) Err.invalidAccountData s = _
  rw [SolanaM.require, ite_eq_right (by simpa using h)]
  rfl

set_option maxHeartbeats 1600000 in
theorem signerPayload (id : UInt16) (bump : UInt8) :
    Examples.VaultTransfer.seedBytes (id.toUInt64 ||| (bump.toUInt64 <<< (32 : UInt64))) =
      [118,97,117,108,116,95,97,117,116,104,id.toUInt8,(id >>> 8).toUInt8,0,0,bump] := by
  simp only [Examples.VaultTransfer.seedBytes, u64ToLeBytes, List.take_succ_cons, List.take_zero,
    List.cons_append, List.nil_append, List.cons.injEq, and_true]
  repeat' apply And.intro
  all_goals first | rfl | skip
  all_goals
    apply UInt8.toBitVec_inj.mp
    apply BitVec.eq_of_getLsbD_eq
    intro i hi
    have bits : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 := by omega
    rcases bits with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> simp

end Pilot.Rewrite

open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "Pilot.Before."
  LeanSVM.Verify.Hygiene.auditNamespace "Pilot.Visits."
  LeanSVM.Verify.Hygiene.auditNamespace "Pilot.Rewrite."
