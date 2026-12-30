import LaneControlTail

namespace Program.LaneControlResult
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
open LaneControlTail (applyBook last)
open LaneControlCommit (Output)
open LaneControlRule (Receipt committed)

def host (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : LaneControlRule.Env) :=
  attempt e (message s p xs len) (BankTable.records s p xs)

/-- The syscall records successful invocations. Nested configuration logs
belong to the independently serialized producer, even on later rollback. -/
def Observed (s post : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : LaneControlRule.Env) (x : Receipt) :=
  (x.called = false ∧ x.events = [] ∧ traceOf post = traceOf s ∧
    ∃ c t, preflight p len xs s = .err c t) ∨
  (x.called = true ∧ ∃ seeds v b w a, Prepared s v w p len xs seeds b ∧
    Serialization s p len xs e a ∧
      ((x.events = [] ∧ traceOf post = traceOf s ∧
          ∃ c inner, execute a = .err c inner ∧ traceOf inner = traceOf a.state) ∨
       (x.events = [event s p len xs] ∧ post.logs = s.logs ∧
        post.cpiTrace.length = s.cpiTrace.length+1 ∧
        ∃ inner, Event a inner (event s p len xs))))

def ReceiptOf (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : LaneControlRule.Env) (x : Receipt) : SvmStep Unit → Prop
  | .ok _ post => x.success = true ∧ x.rows = BankTable.records post p xs ∧
      committed x = [event s p len xs] ∧ Output s post p len xs ∧ Observed s post p len xs e x
  | .err c post => x.success = false ∧ x.rows = BankTable.records s p xs ∧ committed x = [] ∧
      OwnerReceipt.visible s (.err c post) = s ∧ Observed s post p len xs e x

variable (ctx : LaneControlAccess.Context s p len xs e)
include ctx

theorem decision :
    (host s p len xs e).success = true ↔
    request s p len xs e ∧ allowed s p len xs e ∧ last s p xs := by
  rw [host,LaneControlAccess.slots _ _ ctx.count]
  exact LaneControlDecision.decision

theorem rows (yes : (host s p len xs e).success = true) (out : Output s post p len xs) :
    (host s p len xs e).rows = BankTable.records post p xs ∧
    (host s p len xs e).called = true ∧ committed (host s p len xs e) = [event s p len xs] := by
  have n := ctx.count
  rw [host,LaneControlAccess.slots _ _ n] at yes
  rw [host,LaneControlAccess.slots s _ n,LaneControlAccess.slots post _ n]
  obtain ⟨records,invoked,logs⟩ := LaneControlEffects.updates yes
  refine ⟨records.trans ?_,invoked,logs⟩
  have fixed (i : Nat) (hi : i < 7) (nw : ¬LaneControlCommit.Writes i) :
      row post p xs i = row s p xs i := out.unchanged.sameRecord i (by omega) nw
  rw [out.laneRow,out.bookRow,fixed 0 (by decide) (by unfold LaneControlCommit.Writes;decide),
    fixed 1 (by decide) (by unfold LaneControlCommit.Writes;decide),
    fixed 3 (by decide) (by unfold LaneControlCommit.Writes;decide),
    fixed 4 (by decide) (by unfold LaneControlCommit.Writes;decide),
    fixed 5 (by decide) (by unfold LaneControlCommit.Writes;decide)]
  rfl

theorem refusal (no : (host s p len xs e).success ≠ true) {c : Ptr}
    (obs : Observed s post p len xs e (host s p len xs e)) :
    ReceiptOf s p len xs e (host s p len xs e) (.err c post) := by
  have failed : (host s p len xs e).success = false := by simpa using no
  refine ⟨failed,?_,?_,rfl,obs⟩
  · rw [host,LaneControlAccess.slots _ _ ctx.count] at failed ⊢
    exact (LaneControlDecision.rollback failed).1
  · simp [LaneControlRule.committed,failed]

end Program.LaneControlResult
