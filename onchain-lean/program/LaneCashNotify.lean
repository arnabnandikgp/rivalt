import LaneCashClaimFrame

namespace Program.LaneCashNotify
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (asBytes field)
open EventBuffer FundBuffer
open LaneEndEventWord (putWord putByte)
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
variable {s t u : SvmState} {ctx p r m b key prior rev : Ptr}
    {ma pos record : Raw} {xs ys : Bytes} {cap n : Nat} {a : Accounts} {plan : Plan}

open LaneCashClaimBody (rates values amounts)
open LaneCashWire (money market)
open LaneCashPlan (out)
open LaneCashEvents (revision first changed)
open LaneEndWire (set)
open LaneEndField (same len)
open Portfolio (Row valid due settled)
open WideDivide (pack)
open WideMemory (value)
variable {x : Row} {y : LaneCashMove.Funds} {ks : List Key} {pair : Option LaneCashPlan.AccountsPaid}

open LaneCashProvisional (Shape root slot ms ps)
open LaneCashPacked (Packed)
open CollectSequence (bind refused)
variable {seq : Ptr} {e : Governance.Env} {rows : List Raw} {req : LaneCashWire.Request}

open LaneCashClaimFrame (Inputs)
open OwnerTriple (logged)

def notify (ctx m p r rev : Ptr) : SolanaM Unit := do
  if rev != 0 || (← LaneCashPool.changed ctx p) then
    LaneCashPool.claim ctx m p r rev

def cost (a : Accounts) (plan : Plan) : Nat := if changed a plan then 296 else 0

structure Report (s t : SvmState) (a : Accounts) (plan : Plan) : Prop where
  trace : traceOf t = traceOf (logged s (first a plan))
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → t.mem j = s.mem j
  level : t.stackSp.toNat + cost a plan = s.stackSp.toNat

variable (h : Inputs s ctx m p r rev a x y pair ks)
include h

theorem step :
    notify ctx m p r rev s = if changed a (out a x y pair ks) then
      LaneCashPool.claim ctx m p r rev s else .ok () s := by
  rw [notify,bind (LaneCashChange.run s ctx p),LaneCashClaimFrame.check h]
  split <;> rfl

theorem decision (ok : revision a < 2^64) :
    ∃ t, notify ctx m p r rev s = .ok () t ∧ Report s t a (out a x y pair ks) := by
  rw [step h]
  split
  next yes =>
    obtain ⟨t,op,log,level⟩ := LaneCashClaimFrame.emit h ok
    have room := h.room
    refine ⟨t,op,?_,log.keep,?_⟩
    · simpa only [first,yes,ite_true] using log.trace
    · rw [level,u64_sub_toNat_noWrap (by exact room),cost,ite_eq_left yes]
      change s.stackSp.toNat-296+296 = _
      omega
  next no =>
    refine ⟨s,rfl,?_,fun _ _ => rfl,?_⟩
    · rw [first,ite_eq_right no,OwnerTriple.noneLogged]
    · rw [cost,ite_eq_right no,Nat.add_zero]

theorem exhausted (over : ¬ revision a < 2^64) :
    notify ctx m p r rev s = if changed a (out a x y pair ks) then
      .err 6010 s else .ok () s := by
  have eq : s.readU64 (r+108) = 0xffffffffffffffff := Classical.byContradiction
    (fun ne => over ((LaneCashClaimTerms.room (LaneCashClaimFrame.seqRead h)).mp ne))
  rw [step h,LaneCashClaim.overflow eq]

end Program.LaneCashNotify
