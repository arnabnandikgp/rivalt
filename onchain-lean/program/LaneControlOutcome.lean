import LaneControlResult

namespace Program.LaneControlOutcome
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

open LaneControlResult (ReceiptOf host)
variable (ctx : LaneControlAccess.Context s p len xs e)
include ctx

theorem entry (ok : preflight p len xs s = .ok seeds v) :
    LaneControl.entry p s = (send p xs seeds >>= fun _ => applyBook p xs) v := by
  rw [LaneControlPrefix.route ctx,MakerClock.bind ok]
  rfl

theorem before (no : ¬request s p len xs e) :
    ReceiptOf s p len xs e (host s p len xs e) (LaneControl.entry p s) := by
  obtain ⟨c,t,op,err,_⟩ := LaneControlPrefix.refused ctx no
  have silent := LaneControlQuiet.before p len xs s
  rw [op] at silent
  rw [err]
  apply LaneControlResult.refusal ctx (fun y => no ((LaneControlResult.decision ctx).mp y).1)
  left
  rw [host,LaneControlAccess.slots _ _ ctx.count,LaneControlDecision.first no]
  exact ⟨rfl,rfl,silent,c,t,op⟩

variable (m : Prepared s v w p len xs seeds b)
include m

theorem failed {err c : Ptr} (h : Serialization s p len xs e a)
    (no : ¬allowed s p len xs e) (innerErr : execute a = .err c inner)
    (quiet : traceOf inner = traceOf a.state) (bad : send p xs seeds v = .err err t) :
    ReceiptOf s p len xs e (host s p len xs e) (LaneControl.entry p s) := by
  have caller := (LaneControlPrefix.staged ctx m.pre).1
  rw [entry ctx m.pre,LaneEndCounter.fail bad]
  apply LaneControlResult.refusal ctx (fun y => no ((LaneControlResult.decision ctx).mp y).2.1)
  have same := LaneControlTail.rejected (m.step.symm.trans bad)
  right
  rw [host,LaneControlAccess.slots _ _ ctx.count,LaneControlDecision.producerRefused caller no]
  refine ⟨rfl,seeds,v,b,w,a,m,h,.inl ⟨rfl,?_,c,inner,innerErr,quiet⟩⟩
  rw [same]
  exact (LaneControlSend.frame ctx m).trace

theorem configured (h : Serialization s p len xs e a) (good : allowed s p len xs e)
    (emitted : Event a inner (event s p len xs))
    (op : send p xs seeds v = .ok () u) (ret : Returned s u p len xs) :
    ReceiptOf s p len xs e (host s p len xs e) (LaneControl.entry p s) := by
  have caller := (LaneControlPrefix.staged ctx m.pre).1
  rw [entry ctx m.pre,MakerClock.bind op]
  rcases LaneControlTail.tail ctx caller good ret with
    ⟨endOk,z,done,out⟩|⟨endBad,c,z,bad,trace⟩
  · rw [done,ReceiptOf]
    have yes := (LaneControlResult.decision ctx).mpr ⟨caller,good,endOk⟩
    obtain ⟨records,called,logs⟩ := LaneControlResult.rows ctx yes out
    have actual := logs
    rw [LaneControlRule.committed,yes,ite_eq_left rfl] at actual
    exact ⟨yes,records,logs,out,.inr ⟨called,seeds,v,b,w,a,m,h,
      .inr ⟨actual,out.quiet,out.calls,inner,emitted⟩⟩⟩
  · rw [bad]
    apply LaneControlResult.refusal ctx (fun y => endBad ((LaneControlResult.decision ctx).mp y).2.2)
    right
    rw [host,LaneControlAccess.slots _ _ ctx.count,LaneControlDecision.provisional caller good endBad]
    simp only [traceOf,Prod.mk.injEq] at trace
    exact ⟨rfl,seeds,v,b,w,a,m,h,.inr ⟨rfl,trace.2.2.1.trans ret.quiet,
      by rw [trace.2.2.2.1,ret.calls],inner,emitted⟩⟩

omit m in
theorem complete (rt : LaneControlBridge.Runtime s p len xs e) :
    ReceiptOf s p len xs e (host s p len xs e) (LaneControl.entry p s) := by
  by_cases caller : request s p len xs e
  · obtain ⟨seeds,v,pre⟩ := (LaneControlPrefix.decision ctx).mpr caller
    obtain ⟨b,w,packet⟩ := LaneControlSend.prepare ctx rt.high pre
    rcases LaneControlBridge.producer ctx rt packet with ⟨yes,a,i,u,h,log,op,ret⟩|⟨no,a,i,c,err,t,h,bad,silent,fail⟩
    · exact configured ctx packet h yes log op ret
    · exact failed ctx packet h no bad silent fail
  · exact before ctx caller

end Program.LaneControlOutcome
