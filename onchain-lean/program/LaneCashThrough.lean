import LaneCashSettled

namespace Program.LaneCashThrough
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open LaneCashPayRun (Refusal)
open Governance (Env)
open LaneCashHost (placement)
open LaneCashIdle (inactive)
open CollectSequence (bind)
open CollectPoolLocator (Layout)
open LaneCashBank (Bank)
open LaneCashEvents (first revision)
open LaneCashPageNames (data)
open OwnerTriple (logged)
open LaneCashProvision (Original)
open LaneCashWindow (Window)
open LaneCashDirection (takeStep through)
open LaneCashMigration (Mode Service)
open LaneCashSettled (Settled)
variable {s t u z : SvmState} {ctx ip r layout m keyPtr : Ptr} {a : Accounts} {rows : List Raw}
    {e : Env} {D : Layout} {plan : Plan} {req : Request} {out : Venue.Tick.Change}
    {env : FirmRule.Env} {older : List Key} {lp budget amount : Ptr}

def Refused (s : SvmState) (op : SolanaM Unit) (events : List Bytes) :=
  ∃ code t, op s = .err code t ∧ traceOf t = traceOf (logged s events)

def Result (D : Layout) (s : SvmState) (ctx m ip lp budget r amount layout : Ptr)
    (a : Accounts) (rows : List Raw) (e : Env) (req : Request) :=
  let op := through ctx m ip lp budget r amount layout 0 req.into
  (∃ plan out u, LaneCashPlan.plan e a rows req = some plan ∧ revision a < 2^64 ∧
    placement e a rows plan = some out ∧ op s = .ok () u ∧
    Settled D s u ctx m ip r a rows plan out) ∨
  ((LaneCashPlan.plan e a rows req = none ∨ ¬revision a < 2^64) ∧ Refusal s op) ∨
  (∃ plan, LaneCashPlan.plan e a rows req = some plan ∧ revision a < 2^64 ∧
    placement e a rows plan = none ∧ Refused s op (first a plan))

def Calls (D : Layout) (s : SvmState) (ctx m ip lp budget r amount layout : Ptr)
    (a : Accounts) (rows : List Raw) (e : Env) (req : Request) :=
  ¬inactive a → ∀ plan t, LaneCashPlan.plan e a rows req = some plan →
    takeStep ctx m ip lp budget r amount req.into s = .ok () t →
    Service D s t ctx ip r layout a rows e plan

theorem decision (mode : Mode D z s ctx ip a rows e older)
    (orig : Original D s ctx m ip r keyPtr a) (dir : LaneCashWire.directory env a)
    (bank : Bank D s ctx rows older) (win : Window D rows)
    (room : 1728 ≤ s.stackSp.toNat)
    (data : BytesAt s layout a.layout.data) (len : a.layout.data.length = 64)
    (left : ip.toNat+157 ≤ layout.toNat) (right : layout.toNat+64 ≤ r.toNat)
    (withdraw : req.into = false → LaneCashDirection.Services s ctx m ip lp budget amount a rows older e)
    (service : Calls D s ctx m ip lp budget r amount layout a rows e req)
    (value : req.amount = amount.toNat) :
    Result D s ctx m ip lp budget r amount layout a rows e req := by
  rcases LaneCashDirection.decision (layout:=layout) (extra:=0) orig bank win
    (by omega) withdraw value with ⟨plan,t,ok,op,seq,ready⟩|no
  · rcases LaneCashMigration.decision mode orig dir ok win ready room data len left right
      (fun on => service on _ _ ok op) with
      ⟨rev,out,u,put,move,done⟩|⟨bad,code,u,fail,tr⟩
    · exact Or.inl ⟨plan,out,u,ok,rev,put,by rw [through,bind op,move],
        LaneCashSettled.combine (req:=req) orig ready done⟩
    · have err : through ctx m ip lp budget r amount layout 0 req.into s = .err code u := by
        rw [through,bind op,fail]
      have trace := tr.trans ready.trace
      by_cases rev : revision a < 2^64
      · exact Or.inr (Or.inr ⟨plan,ok,rev,bad.resolve_left (fun no => no rev),code,u,err,trace⟩)
      · rw [first,ite_eq_right (mt seq rev),OwnerTriple.noneLogged] at trace
        exact Or.inr (Or.inl ⟨Or.inr rev,code,u,err,trace⟩)
  · exact Or.inr (Or.inl no)

end Program.LaneCashThrough
