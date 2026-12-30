import LaneCashIdleEvent

namespace Program.LaneCashIdleInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan journal witnesses)
open LaneCashProvision (Original)
open LaneCashReplica (image)
open LaneCashBank (Bank)
open LaneCashWindow (Window)
open CollectPoolLocator (Layout)
open Governance (Env)
open LaneCashReady (Ready)
open LaneCashHost (placement)
open LaneCashDestination (licensed Built)
open LaneCashIdle (inactive result)
open ReleaseChanged (present)
open LaneCashMemberFrame (throughFrame afterFrame)
variable {s t u : SvmState} {ctx m ip r keyPtr : Ptr} {a : Accounts} {rows : List Raw}
    {req : Request} {D : Layout} {e : Env} {plan : Plan} {w : Ptr} {dir : Bool} {depth : Nat}
    {env : FirmRule.Env}

structure Context (D : Layout) (s t : SvmState) (ctx m ip r keyPtr : Ptr) (a : Accounts)
    (rows : List Raw) (plan : Plan) (req : Request) (e : Env) (env : FirmRule.Env) : Prop where
  orig : Original D s ctx m ip r keyPtr a
  dir : LaneCashWire.directory env a
  prior : LaneCashPrior.valid e a rows
  ok : LaneCashPlan.plan e a rows req = some plan
  off : inactive a
  old : present s (ctx+240) = false
  window : Window D rows
  ready : Ready D s t ctx m ip a rows plan [] req.into
  room : 1056 ≤ s.stackSp.toNat

variable (h : Context D s t ctx m ip r keyPtr a rows plan req e env)
include h

theorem before (im : Built t u ctx ip w a plan) :
    TickRecord.Record u ctx r a.execution ∧ Bank D u ctx (journal plan rows) (witnesses plan) ∧
    present u (ctx+240) = false ∧ 256 ≤ u.stackSp.toNat ∧ u.stackSp.toNat ≤ ctx.toNat := by
  have frame := (LaneCashIdle.hold h.ok h.off im).2.1
  have below := h.ready.bank.view.lo
  have low := h.orig.bounds.low
  have room := h.room
  have lev := h.ready.level
  have depth := frame.level
  have lim := LaneCashMemberStart.budget a plan req.into
  have image := LaneCashRetained.record h.orig h.ok h.window h.ready
  have bank := h.ready.bank
  rw [List.append_nil] at bank
  obtain ⟨lo,start,mid,key,last,endAt⟩ := h.orig.bounds
  refine ⟨afterFrame h.orig.bounds below h.orig.shape image frame,
    throughFrame bank (LaneCashCarry.window h.window plan) (by omega) frame,?_,by omega,by omega⟩
  have a1 : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have a2 : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  have bot := h.orig.below
  have keep := h.ready.keep (ctx+240) (by omega) (by omega) (by omega)
    (by omega) (by omega) (by omega) (by omega) (by omega)
    (LaneCashRetained.away h.ok h.window (by omega))
  have eq : u.readU8 (ctx+240) = s.readU8 (ctx+240) :=
    (frame.keep _ (by omega) (by omega)).trans keep
  rw [present,eq];exact h.old

theorem model (yes : licensed a = true) :
    placement e a rows plan =
      if Cross.accountSet rows (witnesses plan) then some (result a plan rows) else none := by
  have move := LaneCashIdle.model h.dir h.prior h.ok h.off
  unfold licensed at yes
  unfold placement
  rw [yes,move]
  cases mask : Cross.accountSet rows (witnesses plan) <;>
    simp [result,guard,mask]

end Program.LaneCashIdleInput
