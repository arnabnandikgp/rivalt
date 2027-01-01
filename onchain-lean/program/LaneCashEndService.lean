import LaneCashEndFrame

namespace Program.LaneCashEndService
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request money)
open LaneCashPlan (Plan)
open Governance (Env)
open LaneCashHost (early)
open CollectPoolLocator (Layout)
open LaneCashSettled (append)
open LaneCashEvents (first last)
open OwnerTriple (logged)
open LaneCashRevisions (Advanced)
open LaneEndField (same)
open LaneCashClaimTerms (fromPlan)
open AccountView (dataPtr)
open LaneCashLast (Inputs events)
open LaneCashLastFrame (SourceData)
open LaneCashEndInput (Input)
open LaneCashEndFrame (keys level images keySource)
variable {s t u z : SvmState} {ctx r p b : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {D : Layout} {plan : Plan} {req : Request} {out : Venue.Tick.Change} {oldFrac : Ptr}
    {amount : Ptr} {ma pos lane : Ptr}

variable (h : Input D z s ctx ma pos lane b r a rows e req plan out)
    (adv : Advanced s t (dataPtr lane) (dataPtr ma) a plan)
include h adv

theorem inputs (room : LaneCashHost.room a = true) :
    Inputs t ma pos lane b a plan := by
  obtain ⟨base,actor,first,lk,second,pk,third,last⟩ := h.extra.order
  have below := h.orig.below
  have hi := h.orig.bounds.low
  obtain ⟨space,depth,aligned⟩ := level h adv
  obtain ⟨actorIm,target,laneKey,budget⟩ := keys h adv
  obtain ⟨laneRev,marginRev⟩ := (Bool.and_eq_true _ _).mp room
  have ne : ma ≠ pos := by
    intro eq
    have same := congrArg (fun p => (dataPtr p).toNat) eq
    change (dataPtr ma).toNat = (dataPtr pos).toNat at same
    omega
  have upper : t.stackSp.toNat ≤ 0x400000000 := by omega
  exact ⟨⟨⟨by omega,upper,aligned⟩,ne,fromPlan h.orig.shape h.paid.planOk,
    of_decide_eq_true marginRev,actorIm,target,⟨adv.marginData.image,by omega⟩,(images h adv).1⟩,
    by omega,⟨adv.lane.image,by omega⟩,laneKey,budget,h.extra.bookData.size,h.extra.capacity.size,
    h.extra.linked,of_decide_eq_true laneRev⟩

theorem events (room : LaneCashHost.room a = true)
    (prior : oldFrac.toNat = (money a).fraction) (value : req.amount = amount.toNat) :
    ∃ u, LaneCashFinalLogs.run ctx ma pos lane b r oldFrac amount req.into t = .ok () u ∧
      traceOf u = traceOf (logged z
        (early a plan out.location ++ last a plan req z.slot.toNat)) ∧
      OwnerScratch.Below t u u.stackSp := by
  have data : SourceData t ctx r oldFrac a out.location :=
    ⟨prior,LaneCashRecordFields.location h.paid.migrated,keySource h adv,
      (images h adv).2,h.paid.revisionOk,(level h adv).1⟩
  obtain ⟨u,op,tr,fr⟩ := LaneCashFinalLogs.emit (inputs h adv room) data h.paid.planOk value
  have before := adv.trace.trans h.paid.trace
  have stamp : t.slot = z.slot := congrArg (fun x => x.2.1) before
  rw [stamp,LaneCashAfter.trace _ before,append] at tr
  exact ⟨u,op,tr,fr⟩

end Program.LaneCashEndService
