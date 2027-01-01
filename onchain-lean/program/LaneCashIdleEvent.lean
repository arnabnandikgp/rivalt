import LaneCashMask
import ReleaseInactive

namespace Program.LaneCashIdleEvent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan journal destination)
open LaneCashOutcome (record)
open LaneCashProvision (Original)
open LaneCashReplica (image)
open CollectPoolLocator (Layout)
open Governance (Env)
open LaneCashEvents (revision membership)
open LaneCashPrior (orders origin)
open LaneEndSigns (wordNat)
open LaneCashIdle (inactive bytes)
open LaneCashMask (finish)
open ReleaseChanged (present)
variable {s t u : SvmState} {ctx m ip r keyPtr layout : Ptr} {a : Accounts} {rows : List Raw}
    {req : Request} {D : Layout} {e : Env} {plan : Plan} {change : Venue.Tick.Change} {j : Ptr}
    {dir : Bool} {env : FirmRule.Env}

def sequence (a : Accounts) : Ptr := UInt64.ofNat (revision a)

theorem increment (ok : revision a < 2^64) :
    Transfer.next (word a.execution 108) = some (sequence a) := by
  rw [Transfer.next_iff,wordNat,sequence,UInt64.toNat_ofNat',Nat.mod_eq_of_lt ok]
  rfl

theorem revised (ok : revision a < 2^64) (data : Bytes) :
    (ReleaseRevision.record a.execution data (sequence a)).data = (record a data).data := by
  change put _ 108 (encode 8 (sequence a).toNat) = _
  rw [sequence,UInt64.toNat_ofNat',Nat.mod_eq_of_lt ok]
  rfl

structure Done (s t : SvmState) (r : Ptr) (a : Accounts) (plan : Plan) : Prop where
  updated : BytesAt t r (record a (bytes a)).data
  trace : traceOf t = traceOf (OwnerTriple.logged s [membership a plan (bytes a)])
  level : t.stackSp.toNat+256 = s.stackSp.toNat
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → ¬ inSpanNat r 124 j → t.mem j = s.mem j

theorem emitted (orig : Original D s ctx m ip r keyPtr a)
    (dir : LaneCashWire.directory env a)
    (prior : LaneCashPrior.valid e a rows) (ok : LaneCashPlan.plan e a rows req = some plan)
    (off : inactive a) (data : TickRecord.Record t ctx r a.execution)
    (new : BytesAt t (ctx+328) (bytes a)) (old : present t (ctx+240) = false)
    (room : 256 ≤ t.stackSp.toNat) (below : t.stackSp.toNat ≤ ctx.toNat)
    (rev : revision a < 2^64) (layout : Ptr) :
    ∃ u, finish ctx layout r t = .ok () u ∧ Done t u r a plan := by
  have lo := orig.bounds.low
  have x : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have y : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  have input : ReleaseInactive.Input t ctx r a.domain a.layout a.execution
      (origin a) (destination plan) (orders a) :=
    ⟨LaneCashIdle.metadata dir prior ok off,fun h => (LaneCashPrior.pending prior h).2,
      LaneCashIdle.flat prior off,data,new,orig.shape.link,room,old,by omega,by omega⟩
  obtain ⟨_,u,op,image,trace,level,keep⟩ :=
    ReleaseInactive.receipt input layout (increment rev) e (journal plan rows)
  rw [revised rev] at image
  exact ⟨u,op,image,trace,level,keep⟩

end Program.LaneCashIdleEvent
