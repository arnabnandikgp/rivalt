import CancelPriorDeferred

namespace Program.CancelPriorReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame below)
open CollectSequence (bind refused)
open PlacementTickEntry (Aligned header)
open Venue.Release (leg)
open TickMemberFunds (allowed)
open CancelIsolatedPath (prior)
open LaneCashLeg (spent)
variable {s t u v w z : SvmState} {ctx r a l : Ptr} {ip rec layout : Raw}
    {n m : Nat}
open CancelPriorGate (check Valid)
open CancelPriorInput (checked data)
open PlacementMemberDecision (kind Built)
open CancelMovementSlot (count)
open PlacementSite (Data Admitted)
open PlacementMemberKeep (Local)
open TickMemberRead (orders)
open CollectView (View)
variable {extra : List Raw} {known : List Key}
open CancelPriorDeferred (Deferred)
open PlacementTickWindow (Below)

def Accepted (ip rec layout : Raw) := Valid ip rec layout ∧ Deferred rec

variable (h : CancelPriorInput.Input s ctx r a l ip rec layout)
include h

/-- For any order count a successful initial check preserves account
memory and the event prefix. In particular it cannot create an order
to justify a subsequent successful decrement. -/
theorem unchanged (view : View s ctx extra known)
    (op : prior ctx r a l s = .ok () u) :
    Valid ip rec layout ∧ Below s u ctx ∧ BytesAt u a ip.data := by
  rw [CancelPriorGate.parts,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨t,first,step⟩ := op
  have d := data h first
  have hi := d.high
  have cap := d.limit
  have endAt := d.record.fits
  rw [d.recSize] at endAt
  have fr := (checked h).frame _ first
  have level := fr.level
  have := h.space
  have := h.low
  have := CancelPriorGate.cost s a
  obtain ⟨_,_,_,_,kept,_⟩ := PlacementBefore.success d.src (by omega) endAt
    (CollectView.advance view fr) cap (by omega) step
  have pos := h.pos
  refine ⟨(checked h).iff.mp ⟨_,first⟩,⟨Nat.le_trans kept.stack (by omega),?_,
    kept.quiet.trans fr.trace⟩,FundEvent.move d.src.data (fun j ge _ => kept.keep j (by omega))⟩
  intro j ge
  exact (kept.keep j ge).trans (fr.keep j (by omega))

variable (pending : 0 < count ip)
include pending

theorem complete : (∃ t, prior ctx r a l s = .ok () t) ↔ Accepted ip rec layout := by
  rw [CancelPriorGate.parts]
  constructor
  · rintro ⟨u,op⟩
    obtain ⟨⟨⟩,t,first,last⟩ := (bind_ok_iff ..).mp op
    have yes := (CancelPriorDeferred.tick (data h first) pending).mp ⟨u,last⟩
    exact ⟨(checked h).iff.mp ⟨_,first⟩,yes.2⟩
  · rintro ⟨valid,deferred⟩
    obtain ⟨t,first⟩ := (checked h).iff.mpr valid
    obtain ⟨u,last⟩ := (CancelPriorDeferred.tick (data h first) pending).mpr ⟨valid.2.1,deferred⟩
    exact ⟨u,(bind_ok_iff ..).mpr ⟨(),t,first,last⟩⟩

theorem receipt (op : prior ctx r a l s = .ok () u) :
    Accepted ip rec layout ∧ Local s u ctx (spent s a) ∧ u.readU8 (ctx+240) = 2 := by
  have good := (complete h pending).mp ⟨_,op⟩
  rw [CancelPriorGate.parts,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨t,first,last⟩ := op
  have fr := (checked h).frame t first
  obtain ⟨post,tag⟩ := CancelPriorDeferred.localWrite (data h first) pending last
  have pre : Local s t ctx (spent s a) := ⟨fr.level,fr.trace,fun j ge _ => fr.keep j ge⟩
  exact ⟨good,PlacementMemberKeep.chain pre post,tag⟩

theorem refused : ¬ Accepted ip rec layout ↔
    ∃ code t, prior ctx r a l s = .err code t ∧ OwnerReceipt.visible s (prior ctx r a l s) = s := by
  rw [← complete h pending]
  constructor
  · exact BankShape.rollback
  · rintro ⟨_,_,err,_⟩ ⟨_,op⟩
    rw [err] at op;contradiction

end Program.CancelPriorReceipt
