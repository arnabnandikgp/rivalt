import LaneCashMigrated

namespace Program.LaneCashMigration
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan journal)
open LaneCashPayRun (Refusal)
open Governance (Env)
open LaneCashDestination (location licensed)
open LaneCashHost (placement)
open LaneCashIdle (inactive)
open CollectPoolLocator (Layout)
open LaneCashLivePrior (Live)
open LaneCashEvents (revision)
open LaneCashPageNames (data)
open LaneCashPageFrame (Apart)
open LaneCashMigrated (Migrated)
open LaneCashProvision (Original)
open LaneCashWindow (Window)
open LaneCashReady (Ready)
open LaneCashOldVisit (Response)
open LaneCashLiveDirectory (Assigned)
open LaneCashPageRule (Envelope)
open LaneCashPageTrace (Range)
open LaneCashLiveInput (Tail)
open ReleaseChanged (present)
open CollectTable (input)
variable {s t u v z y : SvmState} {ctx ip r layout m keyPtr : Ptr} {a : Accounts} {rows : List Raw}
    {e : Env} {k dest : Key} {D : Layout} {plan : Plan} {req : Request} {out : Venue.Tick.Change}
    {env : FirmRule.Env} {older : List Key}

def Mode (D : Layout) (z s : SvmState) (ctx ip : Ptr) (a : Accounts) (rows : List Raw)
    (e : Env) (older : List Key) :=
  (inactive a ∧ older = [] ∧ LaneCashPrior.valid e a rows ∧ present s (ctx+240) = false) ∨
  (¬inactive a ∧ ∃ k, older = [k] ∧ Live D z s ctx ip a e rows k)

structure Service (D : Layout) (s t : SvmState) (ctx ip r layout : Ptr) (a : Accounts)
    (rows : List Raw) (e : Env) (plan : Plan) : Prop where
  pid : Address.Stored (input s) (s.readU64 ctx) e.runtime.clearing
  tail : Tail D rows ip (s.readU64 ctx)
  envelope : Envelope e a rows
  assigned : Assigned e a rows
  apart : Apart D
  call : licensed a = true → ∀ u,
    TickAfter.make ctx ip (t.readU64 (ip+45)) (t.readU64 (layout+46)) t = .ok () u →
    ∃ dest, Response u ctx r (ctx+328) e a (location a plan) dest ∧
      Range u (journal plan rows) dest

def Result (D : Layout) (t : SvmState) (ctx layout r ip : Ptr) (a : Accounts)
    (rows : List Raw) (e : Env) (plan : Plan) :=
  let op := LaneCash.migrate ctx layout r ip 0
  (revision a < 2^64 ∧ ∃ out y, placement e a rows plan = some out ∧ op t = .ok () y ∧
    Migrated D t y ctx r a rows plan out) ∨
  ((¬revision a < 2^64 ∨ placement e a rows plan = none) ∧ Refusal t op)

theorem decision (mode : Mode D z s ctx ip a rows e older)
    (orig : Original D s ctx m ip r keyPtr a) (dir : LaneCashWire.directory env a)
    (ok : LaneCashPlan.plan e a rows req = some plan) (win : Window D rows)
    (ready : Ready D s t ctx m ip a rows plan older req.into)
    (room : 1728 ≤ s.stackSp.toNat)
    (data : BytesAt s layout a.layout.data) (len : a.layout.data.length = 64)
    (left : ip.toNat+157 ≤ layout.toNat) (right : layout.toNat+64 ≤ r.toNat)
    (service : ¬inactive a → Service D s t ctx ip r layout a rows e plan) :
    Result D t ctx layout r ip a rows e plan := by
  rcases mode with ⟨off,rfl,prior,skip⟩|⟨on,k,rfl,live⟩
  · have h : LaneCashIdleInput.Context D s t ctx m ip r keyPtr a rows plan req e env :=
      ⟨orig,dir,prior,ok,off,skip,win,ready,by omega⟩
    rcases LaneCashIdleMigration.decision h data len left right with
      ⟨rev,put,u,v,op,fr,done⟩|no
    · have bank := ready.bank
      rw [List.append_nil] at bank
      exact Or.inl ⟨rev,_,v,put,op,LaneCashMigrated.idle bank fr done orig.bounds⟩
    · exact Or.inr no
  · obtain ⟨pid,tail,lim,assigned,apart,call⟩ := service on
    have h : LaneCashLiveInput.Input D z s t ctx m ip r keyPtr layout a rows plan req e env k :=
      ⟨orig,dir,live,on,ok,win,ready,room,data,len,left,right,pid,tail,lim,assigned,
        LaneCashPageFrame.large apart,call⟩
    rcases LaneCashLiveMigration.decision h with ⟨rev,out,v,put,op,post⟩|no
    · exact Or.inl ⟨rev,out,v,put,op,LaneCashMigrated.active post put orig.bounds apart⟩
    · exact Or.inr no

end Program.LaneCashMigration
