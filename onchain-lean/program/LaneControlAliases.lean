import LaneControlOutcome
import LaneEndProjected

namespace Program.LaneControlAliases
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

open LaneEndProjected (Matches)
variable {accounts : List Raw}

def Layout (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  Unique xs ∧ xs.length = 7 ∧ Select s p len xs

theorem names (canonical : BankAlias.Canonical xs keys) (rows : Matches s p xs keys accounts) :
    (accounts.map (·.account.key)).Nodup ↔ Unique xs := by
  constructor
  · exact fun unique => (BankAlias.distinct canonical).mpr (LaneEndProjected.names rows unique)
  · intro unique
    have distinct := (BankAlias.distinct canonical).mp unique
    rw [rows.names,List.Nodup,List.pairwise_map,List.pairwise_iff_getElem]
    intro i j hi hj lt
    rw [List.length_range] at hi hj
    rw [List.getElem_range,List.getElem_range]
    exact distinct j hj i lt

theorem initial (canonical : BankAlias.Canonical xs keys)
    (rows : Matches s p xs keys accounts) (bad : ¬ Layout s p len xs) :
    attempt e (message s p xs len) accounts = LaneControlRule.reject accounts false [] := by
  have size : accounts.length = xs.length := by
    simpa using congrArg List.length rows.names
  have fromKeys := (names canonical rows).mp
  unfold attempt
  split
  · rename_i o r l c a d b
    split
    · rename_i before
      obtain ⟨tag,wide,distinct,_⟩ := LaneControlDecision.caller.mp before
      rw [message,BankWire.length] at wide
      simp only [List.length_cons,List.length_nil] at size
      exact (bad ⟨fromKeys distinct,by omega,by omega,tag⟩).elim
    · rfl
  · rfl

theorem silent (wire : BankObserved.Input s p xs len) (bad : ¬Layout s p len xs) :
    ∃ code t, LaneControl.entry p s = .err code t ∧ traceOf t = traceOf s := by
  by_cases many : 7 ≤ xs.length
  · by_cases tag : Select s p len xs
    · have start : LaneControl.entry p s = (preflight p len xs >>= finish p xs) s := by
        rw [dispatch wire.wire wire.low many tag]
        simp only [preflight,finish,LaneControlRoute.run,GovernRole.assoc,CreateInvoke.pureBind]
      have quiet := LaneControlQuiet.before p len xs s
      cases pre : preflight p len xs s with
      | err code t =>
        rw [pre] at quiet
        exact ⟨code,t,start.trans (LaneEndCounter.fail pre _),quiet⟩
      | ok key t =>
        simp only [preflight,bind_ok_iff,OwnerContext.one] at pre
        obtain ⟨_,first,_,id,_,_,_,_,valid,_⟩ := pre
        have n := (LaneControlOriginal.count wire valid).2
        exact (bad ⟨fun i hi => LaneControlOriginal.original wire many first id i (by omega),n,tag⟩).elim
    obtain ⟨c,err⟩ := wrong wire.wire wire.low many tag
    exact ⟨c,s,err,rfl⟩
  exact ⟨_,s,small wire.wire (by omega),rfl⟩

end Program.LaneControlAliases
