import CancelMovementPage

namespace Program.CancelMovementRefusal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementMemberDecision (kind Built)
open PlacementMemberSource (Source)
open TickMemberRead (orders)
open Venue.Release (leg)
open PlacementSite (Data origin site shard)
open BankReleaseMark (Mark)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {ctx a l r held dest : Ptr} {ip rec layout : Raw}
open CancelMovementSlot (count changed preserved)
open CancelMovement (prepare plan select check)
open CancelMovementBranch (target)
open PlacementMemberWidth (Eligible)
open TickMemberImage (Image)
open TickMemberTag (tag)
open CancelMovementMember (Prepared admitted idleBytes)
open PlacementBefore (cost)
open PlacementMemberKeep (Local)
open CollectView (View)
variable {extra : List Raw} {prior : List Key}
open CancelMovementPlan (lookup capacity)
open PlacementTickWindow (Below)
variable {k : Key} {raw : Raw}
open CancelMovementVisit (Arrival Outcome pageFrame depth)
open CancelMovementResult (Input Valid)
open TickAddress (search buffer)
open CollectTable (input)
open Governance (field)
variable {e : Governance.Env}

variable {code : Ptr}

theorem member (err : prepare ctx a l s = .err code t) :
    plan ctx r a l s = .err code t := by
  rw [plan,refused err]

variable (h : Input s t ctx r a l ip layout held extra prior)
    (op : prepare ctx a l t = .ok () v)
include h op

/-- Page lookup failures take precedence over sequence overflow. -/
theorem page (live : target ip = 1)
    (err : Tick.page ctx r (ctx+240) v = .err code u) :
    plan ctx r a l t = .err code u := by
  have src := CancelMovementSlot.source h.source h.change
  have active := (CancelMovementBranch.mapping h.source.data h.source.size h.change).2.2.1.trans live
  have out := CancelMovementMember.prepared src h.scale op
  have fail : lookup ctx r (changed ip held) v = .err code u := by
    rw [lookup,ite_eq_left active,CancelMovementPlan.page,refused err]
  rw [CancelMovementPlan.selectRun op out,refused fail]

theorem overflow (full : t.readU64 (r+108) = 0xffffffffffffffff)
    (find : lookup ctx r (changed ip held) v = .ok () u) :
    plan ctx r a l t = .err 6010 u ∧ Below t u ctx := by
  have src := CancelMovementSlot.source h.source h.change
  have out := CancelMovementMember.prepared src h.scale op
  have fr := (CancelMovementOutcome.outcome h.view h.hi h.room out find).frame
  refine ⟨?_,fr⟩
  rw [CancelMovementPlan.selectRun op out,bind find,CancelMovementPlan.checkRun,
    CancelMovementOutcome.preservedSequence fr h.apart h.endAt,ite_eq_left full]

theorem missing (live : target ip = 1)
    (rt : CancelMovementPage.Runtime t ctx r a l e ip rec layout extra)
    (answer : Venue.Tick.pageKey e layout (shard rec) (site ip layout) = some k)
    (absent : RiskWire.lookup extra k = none) :
    ∃ u, plan ctx r a l t = .err 6022 u ∧ Below t u ctx := by
  have bank := CancelMovementPage.ready h rt live op
  obtain ⟨u,err,fr⟩ := TickVisit.missing (bank.visit k answer) absent
  have src := CancelMovementSlot.source h.source h.change
  have out := CancelMovementMember.prepared src h.scale op
  have prior := PlacementMemberKeep.below (PlacementBefore.frame out.built h.hi) h.view.lo
  have level := fr.level
  have stack := prior.stack
  have low := bank.view.lo
  exact ⟨u,page h op live err,by omega,
    fun j ge => (fr.keep j (by omega)).trans (prior.keep j ge),fr.trace.trans prior.quiet⟩

end Program.CancelMovementRefusal
