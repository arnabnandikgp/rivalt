import LaneCashLastFrame

namespace Program.LaneCashFinalLogs
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request money)
open LaneCashPlan (Plan)
open Governance (Env)
open CollectSequence (bind)
open LaneCashSettled (append)
open LaneCashOutcome (position record)
open LaneCashEvents (fraction last)
open OwnerTriple (logged)
open AccountView (dataPtr)
open LaneCashLast (Inputs events)
open LaneCashLastFrame (SourceData adjustment)
variable {s t u z : SvmState} {ctx r b j : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {plan : Plan} {req : Request} {loc : Bytes} {oldFrac : Ptr} {amount : Ptr} {ma pos lane : Ptr}

def optional (a : Accounts) (plan : Plan) :=
  if plan.after.fraction = (money a).fraction then [] else [fraction a plan]

def run (ctx ma pos lane b r oldFrac amount : Ptr) (dir : Bool) : SolanaM Unit := do
  adjustment ctx (dataPtr pos) r oldFrac
  LaneCashLast.finish ma pos lane b amount dir

variable (h : Inputs s ma pos lane b a plan)
    (data : SourceData s ctx r oldFrac a loc)
    (ok : LaneCashPlan.plan e a rows req = some plan)
include h data ok

theorem prepare :
    ∃ t, adjustment ctx (dataPtr pos) r oldFrac s = .ok () t ∧
      traceOf t = traceOf (logged s (optional a plan)) ∧
      OwnerScratch.Below s t t.stackSp ∧ t.stackSp.toNat ≤ s.stackSp.toNat ∧
      Inputs t ma pos lane b a plan := by
  rw [LaneCashLastFrame.test h data,optional]
  by_cases eq : plan.after.fraction = (money a).fraction
  · rw [ite_eq_left eq,ite_eq_left eq,OwnerTriple.noneLogged]
    exact ⟨s,rfl,rfl,⟨rfl,fun _ _ => rfl⟩,Nat.le_refl _,h⟩
  rw [ite_eq_right eq,ite_eq_right eq]
  have shape := h.move.terms.shape
  have room := data.room
  have input : LaneCashFraction.Inputs s ctx (dataPtr pos) r a.position.account.key
      (position a plan) (record a loc) :=
    ⟨by omega,data.key,h.move.posData,data.recordData,LaneCashCopy.size shape plan,
      LaneCashRecordFields.size shape data.size⟩
  obtain ⟨t,op,emit⟩ := LaneCashFraction.run input oldFrac
  have depth := LaneCashFraction.depth op
  rw [LaneCashRecordFields.payload shape ok data.size data.revisionOk data.prior] at emit
  have low : t.stackSp.toNat ≤ s.stackSp.toNat := by
    rw [depth,u64_sub_toNat_noWrap (by change 128 ≤ _;omega)]
    omega
  have frame : OwnerScratch.Below s t t.stackSp := ⟨rfl,emit.keep⟩
  exact ⟨t,op,emit.trace,frame,low,LaneCashLastFrame.moved h room frame depth⟩

theorem emit (value : req.amount = amount.toNat) :
    ∃ u, run ctx ma pos lane b r oldFrac amount req.into s = .ok () u ∧
      traceOf u = traceOf (logged s (last a plan req s.slot.toNat)) ∧
      OwnerScratch.Below s u u.stackSp := by
  obtain ⟨t,op,tr,frame,low,ready⟩ := prepare h data ok
  have stamp : t.slot = s.slot := congrArg (fun z => z.2.1) tr
  obtain ⟨u,send,events,after⟩ := LaneCashLast.ordered ready value
  refine ⟨u,by rw [run,bind op,send],?_,rfl,?_⟩
  · rw [events,stamp,LaneCashAfter.trace _ tr,append]
    rfl
  · intro j ge
    exact (after.keep j (by omega)).trans (frame.keep j ge)

end Program.LaneCashFinalLogs
