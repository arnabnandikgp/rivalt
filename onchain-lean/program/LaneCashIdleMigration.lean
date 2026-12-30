import LaneCashIdleInput

namespace Program.LaneCashIdleMigration
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan witnesses)
open LaneCashPayRun (Refusal)
open CollectPoolLocator (Layout)
open CollectSequence (bind refused)
open Governance (Env)
open LaneCashEvents (revision)
open LaneCashPrior (orders)
open LaneEndField (len)
open TickMemberTag (tag)
open TickMemberFrame (Frame)
open TickAfter (page)
open LaneCashHost (placement)
open LaneCashDestination (licensed Built)
open LaneCashIdle (result)
open LaneCashMask (check)
open LaneCashMemberFrame (noPage)
open LaneCashIdleEvent (Done emitted)
open LaneCashIdleInput (Context)
variable {s t u : SvmState} {ctx m ip r keyPtr layout : Ptr} {a : Accounts} {rows : List Raw}
    {req : Request} {D : Layout} {e : Env} {plan : Plan} {w dst : Ptr} {v : SvmState}
    {used : List Key} {env : FirmRule.Env}

def Verdict (t : SvmState) (ctx layout r ip : Ptr) (a : Accounts) (plan : Plan)
    (e : Env) (rows : List Raw) :=
  let op := LaneCash.migrate ctx layout r ip 0
  (revision a < 2^64 ∧ placement e a rows plan = some (result a plan rows) ∧
    ∃ u v, op t = .ok () v ∧ Frame t u (ctx+328) 0 ∧ Done u v r a plan) ∨
  ((¬revision a < 2^64 ∨ placement e a rows plan = none) ∧ Refusal t op)

variable (h : Context D s t ctx m ip r keyPtr a rows plan req e env)
include h

theorem reached (yes : licensed a = true) (im : Built t u ctx ip w a plan)
    (step : Tick.after ctx r ip layout (t.readU64 (ip+45)) t =
      page ctx r (tag plan.position (orders a) == 1) u) :
    Verdict t ctx layout r ip a plan e rows := by
  obtain ⟨data,bank,old,room,below⟩ := LaneCashIdleInput.before h im
  obtain ⟨_,fr,dst⟩ := LaneCashIdle.hold h.ok h.off im
  have model := LaneCashIdleInput.model h yes
  have checked := noPage data h.ok h.off im step
  by_cases rev : revision a < 2^64
  · rw [ite_eq_left rev] at checked
    have used := LaneCashMask.complete bank.view 0
    cases mask : Cross.accountSet rows (witnesses plan)
    · rw [mask] at model used
      refine Or.inr ⟨Or.inr model,6028,u,?_,fr.quiet⟩
      rw [LaneCashMask.parts,bind checked,refused (show check ctx 0 u = .err 6028 u from used)]
    · rw [mask] at model used
      obtain ⟨v,step,last⟩ := emitted h.orig h.dir h.prior h.ok h.off data dst old room below rev layout
      refine Or.inl ⟨rev,model,u,v,?_,fr,last⟩
      rw [LaneCashMask.parts,bind checked,bind (show check ctx 0 u = .ok () u from used)]
      exact step
  · rw [ite_eq_right rev] at checked
    refine Or.inr ⟨Or.inl rev,6010,u,?_,fr.quiet⟩
    rw [LaneCashMask.parts,refused checked]

theorem decision (layoutIm : BytesAt s layout a.layout.data) (len : a.layout.data.length = 64)
    (after : ip.toNat+157 ≤ layout.toNat) (before : layout.toNat+64 ≤ r.toNat) :
    Verdict t ctx layout r ip a plan e rows := by
  have wd := LaneCashRetained.widthWord h.orig h.ok h.window h.ready layoutIm len after before
  have ready := LaneCashMemberStart.start h.orig h.prior h.ok h.ready wd (Nat.le_trans (by decide) h.room)
  rcases LaneCashDestination.decision ready rfl r with ⟨yes,_,u,im,step⟩|⟨bad,code,u,fail,quiet⟩
  · exact reached h yes im step
  · refine Or.inr ⟨Or.inr (LaneCashPlacement.excluded h.ok bad),code,u,?_,quiet⟩
    rw [LaneCashMask.parts,refused fail]

end Program.LaneCashIdleMigration
