import LaneControlQuiet

namespace Program.LaneControlTail
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneControlRoute
open MakerDynamic (data name)
open GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankOriginal (Unique)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : LaneControlRule.Env} {keys : Nat → Key}
open LaneControlAccess (request)
open LaneControlRule (target attempt)
open LaneControlDecision (Callee Last)
open LaneControlWire (payload)
open MakerManageRule (changed configured)
open LaneControlInner (allowed updated event)
open LaneControlPrefix (Staged preflight finish)
open LaneControlPacket (Packet roles)
open LaneControlTable (invoke views)
open CpiInvokeAuto
variable {seeds b : Ptr}
open LaneControlInner (execute Serialization)
open LaneControlSend (Prepared Book)
variable {a : LaneControlInner.Input} {inner : SvmState}
open LaneControlBridge (Returned publication Event)
open LaneControlDepth (room advance)
open LaneControlFront (image)
open AccountView (dataPtr)

open LaneControlCommit (Output)
def last (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  Last (row s p xs 1) (row s p xs 2) (row s p xs 6)

def applyBook (p : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  verify p xs
  LaneControl.advance (lane p xs)

theorem tail (ctx : LaneControlAccess.Context s p len xs e)
    (caller : request s p len xs e) (good : allowed s p len xs e)
    (ret : Returned s u p len xs) :
    (last s p xs ∧ ∃ post, applyBook p xs u = .ok () post ∧ Output s post p len xs) ∨
    (¬last s p xs ∧ ∃ code post, applyBook p xs u = .err code post ∧ traceOf post = traceOf u) := by
  have spec := LaneControlVerify.spec ctx caller good ret
  have quiet : observed (applyBook p xs u) = traceOf u := LaneControlQuiet.tail p xs u
  have failed : ∀ err post, applyBook p xs u = .err err post → traceOf post = traceOf u := by
    intro err post bad
    rw [bad] at quiet
    exact quiet
  cases read : verify p xs u with
  | err code t =>
    have no : ¬ LaneControlVerify.Match s p xs := by
      intro ok
      obtain ⟨_,good⟩ := spec.iff.mpr ok
      rw [read] at good;contradiction
    have error : applyBook p xs u = .err code t := LaneEndCounter.fail read _
    exact .inr ⟨fun yes => no yes.1,code,t,error,failed _ _ error⟩
  | ok x t =>
    cases x
    have matchBook := spec.iff.mp ⟨_,read⟩
    have fr := spec.frame _ read
    have step : applyBook p xs u = LaneControl.advance (lane p xs) t := by
      rw [applyBook,MakerClock.bind read]
    rcases LaneControlAdvance.step (LaneControlCommit.account ctx caller ret fr) with
      ⟨fits,v,op,_⟩|⟨no,v,err,_⟩
    · exact .inl ⟨⟨matchBook,fits⟩,v,step.trans op,(LaneControlCommit.written ctx caller ret fr op).2⟩
    · exact .inr ⟨fun yes => no yes.2,6010,v,step.trans err,failed _ _ (step.trans err)⟩

theorem rejected {err : Ptr} (bad : invoke b (seeds+96) w = .err err t) : t = w := by
  unfold invoke at bad
  simp only [Bind.bind,SolanaM.bind] at bad
  cases op : sysInvokeSignedC b (b+88) 3 (seeds+96) 1 w with
  | err code u =>
    rw [op] at bad
    cases bad
    unfold sysInvokeSignedC at op
    split at op
    · cases op;rfl
    dsimp only at op
    split at op
    · cases op;rfl
    split at op
    · cases op;rfl
    try dsimp only at op
    split at op
    · cases op;rfl
    split at op
    · cases op;rfl
    try dsimp only at op
    split at op
    · cases op;rfl
    split at op
    · cases op;rfl
    contradiction
  | ok rc u =>
    rw [op] at bad
    unfold sysInvokeSignedC at op
    split at op
    · contradiction
    dsimp only at op
    split at op
    · contradiction
    split at op
    · contradiction
    try dsimp only at op
    split at op
    · contradiction
    split at op
    · contradiction
    try dsimp only at op
    split at op
    · contradiction
    split at op
    · contradiction
    cases op
    contradiction

end Program.LaneControlTail
