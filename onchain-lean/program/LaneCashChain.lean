import LaneCashPriorState

namespace Program.LaneCashChain
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open LaneCashPrior (shard)
open LaneCashPayRun (Refusal)
open Governance (Env)
open LaneCashHost (placement early)
open LaneCashIdle (inactive)
open CollectSequence (bind refused)
open CollectPoolLocator (Layout)
open LaneCashBank (Bank)
open LaneCashEvents (first revision)
open LaneCashPageNames (data)
open OwnerTriple (logged)
open LaneCashMigrated (clear)
open LaneCashProvision (Original)
open LaneCashWindow (Window)
open LaneCashDirection (through)
open LaneCashSettled (Settled free)
open LaneCashPrevious (Prefix)
open LaneCashOldFrame (Outside)
open LaneCashPriorState (Prior)
open LaneCashThrough (Refused)
variable {s t u z : SvmState} {ctx ip r layout m keyPtr j : Ptr} {a : Accounts} {rows : List Raw}
    {e : Env} {D : Layout} {plan : Plan} {req : Request} {c : Venue.Tick.Cell}
    {out : Venue.Tick.Change} {env : FirmRule.Env} {older : List Key} {lp budget amount : Ptr}

def run (ctx m ip lp budget r amount layout : Ptr) (dir : Bool) : SolanaM Unit := do
  LaneCashRisk.previous ctx ip r layout
  through ctx m ip lp budget r amount layout 0 dir

structure Input (D : Layout) (z : SvmState) (ctx m ip r layout keyPtr : Ptr) (a : Accounts)
    (rows : List Raw) (env : FirmRule.Env) : Prop where
  orig : Original D z ctx m ip r keyPtr a
  dir : LaneCashWire.directory env a
  bank : Bank D z ctx rows []
  window : Window D rows
  room : 2352 ≤ z.stackSp.toNat
  data : BytesAt z layout a.layout.data
  len : a.layout.data.length = 64
  shardOk : shard a < read a.layout.data 54 2
  left : ip.toNat+157 ≤ layout.toNat
  right : layout.toNat+64 ≤ r.toNat

structure Services (D : Layout) (z : SvmState) (ctx m ip lp budget r amount layout : Ptr)
    (a : Accounts) (rows : List Raw) (e : Env) (req : Request) : Prop where
  previous : ¬inactive a → LaneCashOldVisit.Service z ctx ip r layout a e rows
  later : ∀ older s, LaneCashRisk.previous ctx ip r layout z = .ok () s →
    Prior D z s ctx ip a rows e older →
    (req.into = false → LaneCashDirection.Services s ctx m ip lp budget amount a rows older e) ∧
    LaneCashThrough.Calls D s ctx m ip lp budget r amount layout a rows e req

structure Paid (D : Layout) (z u : SvmState) (ctx m ip r : Ptr) (a : Accounts)
    (rows : List Raw) (e : Env) (req : Request) (plan : Plan) (out : Venue.Tick.Change) : Prop where
  prior : LaneCashPrior.valid e a rows
  planOk : LaneCashPlan.plan e a rows req = some plan
  revisionOk : revision a < 2^64
  migrated : placement e a rows plan = some out
  effects : ∃ s, Settled D s u ctx m ip r a rows plan out
  trace : traceOf u = traceOf (logged z (early a plan out.location))
  align : u.stackSp.toNat % 8 = z.stackSp.toNat % 8
  level : u.stackSp.toNat ≤ z.stackSp.toNat ∧ z.stackSp.toNat ≤ u.stackSp.toNat+2352
  keep : ∀ j : Ptr, z.stackSp.toNat ≤ j.toNat → free D ctx m ip r plan out j → u.mem j = z.mem j

theorem paid (pre : Prior D z s ctx ip a rows e older) (ok : LaneCashPlan.plan e a rows req = some plan)
    (rev : revision a < 2^64) (put : placement e a rows plan = some out)
    (done : Settled D s u ctx m ip r a rows plan out) :
    Paid D z u ctx m ip r a rows e req plan out := by
  have one := pre.level
  have two := done.level
  refine ⟨pre.valid,ok,rev,put,⟨s,done⟩,done.trace.trans (LaneCashAfter.trace _ pre.trace),
    done.align.trans pre.align,⟨by omega,by omega⟩,?_⟩
  intro j ge clear
  have off := clear.1
  exact (done.keep j (by omega) clear).trans (pre.keep j ge (by unfold Outside;omega))

theorem initial (h : Input D z ctx m ip r layout keyPtr a rows env) :
    Prefix z ctx ip r layout a ∧ 0x400000000 ≤ D.base := by
  obtain ⟨hi,low,mid,key,last,endAt⟩ := h.orig.bounds
  exact ⟨⟨h.orig.shape,h.orig.position,h.orig.record,h.data,h.len,h.shardOk,
    Nat.le_trans (by decide) h.room,h.orig.below,by omega,h.left,h.right⟩,by omega⟩

def Result (D : Layout) (z : SvmState) (ctx m ip lp budget r amount layout : Ptr)
    (a : Accounts) (rows : List Raw) (e : Env) (req : Request) :=
  let op := run ctx m ip lp budget r amount layout req.into
  (∃ plan out u, op z = .ok () u ∧ Paid D z u ctx m ip r a rows e req plan out) ∨
  ((¬LaneCashPrior.valid e a rows ∨ LaneCashPlan.plan e a rows req = none ∨
    ¬revision a < 2^64) ∧ Refusal z op) ∨
  (∃ plan, LaneCashPrior.valid e a rows ∧ LaneCashPlan.plan e a rows req = some plan ∧
    revision a < 2^64 ∧ placement e a rows plan = none ∧ Refused z op (first a plan))

theorem decision (h : Input D z ctx m ip r layout keyPtr a rows env)
    (svc : Services D z ctx m ip lp budget r amount layout a rows e req)
    (value : req.amount = amount.toNat) :
    Result D z ctx m ip lp budget r amount layout a rows e req := by
  obtain ⟨pre,high⟩ := initial h
  rcases LaneCashPriorState.decision pre h.bank h.window high svc.previous with
    ⟨older,s,op,state⟩|⟨bad,c,t,no,tr⟩
  · obtain ⟨orig,room,data⟩ := LaneCashPriorState.updated state h.orig h.room h.data h.left
    obtain ⟨withdraw,service⟩ := svc.later older s op state
    rcases LaneCashThrough.decision state.mode orig h.dir state.bank h.window room data
        h.len h.left h.right withdraw service value with
      ⟨plan,out,u,ok,rev,put,step,done⟩|⟨bad,c,t,no,tr⟩|⟨plan,ok,rev,fail,c,t,no,tr⟩
    · exact Or.inl ⟨plan,out,u,by rw [run,bind op,step],paid state ok rev put done⟩
    · exact Or.inr (Or.inl ⟨Or.inr bad,c,t,by rw [run,bind op,no],tr.trans state.trace⟩)
    · exact Or.inr (Or.inr ⟨plan,state.valid,ok,rev,fail,c,t,by rw [run,bind op,no],
        tr.trans (LaneCashAfter.trace _ state.trace)⟩)
  · exact Or.inr (Or.inl ⟨Or.inl bad,c,t,refused no _,tr⟩)

end Program.LaneCashChain
