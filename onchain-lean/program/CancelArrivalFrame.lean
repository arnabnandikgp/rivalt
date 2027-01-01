import CancelArrivalRule

namespace Program.CancelArrivalFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open TickPath (Site)
open TickCell (entry occupied)
open TickHandoff (outsidePage)
open PlacementSite (origin site shard)
open CancelMovementBranch (target)
open BankReleaseMark (Mark)
open CollectSequence (bind refused)
variable {s t u v w : SvmState} {ctx r l cap next : Ptr}
    {rec ip layout raw : Raw} {b : Site} {d : Venue.Tick.Cell} {loc : Bytes}
open CancelArrivalRoute (Record Live accepted stamp log)
open TickRecord (update)
variable {event : Bytes} {n : Nat}
open CancelArrivalStamp (Saved)
open CancelMovementPage (Runtime)
open CancelMovementResult (Receipt)
open CancelMovementVisit (Arrival)
open CollectView (View)
open CollectTable (input)
open AccountView (dataPtr)
variable {a held acc : Ptr} {extra : List Raw} {prior : List Key} {e : Governance.Env} {k : Key}
open CancelArrivalInput (Input point Match)
open CancelMovementResult (Valid)
open CancelMovementPlan (capacity)
open CancelArrivalRule (Allowed Inserted)
variable {g : Nat}

def location (ip layout : Raw) (g : Nat) : Bytes :=
  if target ip = 1 then Venue.Tick.location (site ip layout) g else target ip :: Creation.zeros 26

def payload (ip rec layout : Raw) (g : Nat) :=
  let next := word rec 108+1
  if target ip = 1 then CancelArrivalEvent.event rec.data
    (Venue.Release.memberLog (location ip layout g) (origin ip)) next.toNat
  else PlaceMovement.event rec.data next.toNat

def depth (ip : Raw) : Nat := if target ip = 1 then 632 else 112

theorem widthOf (ip layout : Raw) (g : Nat) : (location ip layout g).length = 27 := by
  rw [location]
  split
  · exact TickRecord.widthLocation ..
  · rfl

structure Effect (t u w : SvmState) (ctx r : Ptr) (ip rec layout : Raw) (g : Nat) : Prop where
  record : BytesAt w r (update rec (location ip layout g)).data
  level : w.stackSp.toNat+depth ip = t.stackSp.toNat
  trace : traceOf w = traceOf (OwnerTriple.logged t [payload ip rec layout g])
  lookup : ∀ j : Ptr, ctx.toNat ≤ j.toNat → j.toNat < ctx.toNat+160 → w.mem j = u.mem j
  keep : ∀ j : Ptr, ctx.toNat+424 ≤ j.toNat → ¬ inSpanNat (r+81) 27 j →
    (target ip = 1 → TickPatch.outside (u.readU64 (ctx+416)) (site ip layout).offset j) →
    w.mem j = t.mem j

variable (h : Input s t ctx r a l e ip rec layout held extra prior)
    (op : CancelMovement.plan ctx r a l t = .ok () u)
include h op

theorem idle (off : target ip ≠ 1) (finish : CancelArrival.finish ctx r l u = .ok () w) :
    Effect t u w ctx r ip rec layout 0 := by
  obtain ⟨v,run,saved⟩ := CancelArrivalRule.idle h op off
  rw [finish] at run
  cases run
  have out := CancelMovementResult.receipt h.movement op
  have sep := h.movement.apart
  have endAt := h.movement.endAt
  have pos : (r+81).toNat = r.toNat+81 := u64_add_ofNat_toNat_noWrap (k:=81) (by omega)
  have lo := h.movement.view.lo
  have stack := out.level
  rw [ite_eq_right off] at stack
  refine ⟨by rw [location,ite_eq_right off];exact saved.record,
    by rw [depth,ite_eq_right off,saved.level];omega,?_,?_,?_⟩
  · rw [payload,ite_eq_right off]
    exact saved.trace.trans (OwnerEmit.loggedTrace _ out.frame.quiet)
  · intro j ge lt
    exact saved.keep j (by omega) (by unfold inSpanNat;omega)
  · intro j ge outside _
    exact (saved.keep j (by omega) outside).trans (out.frame.keep j ge)

theorem entered (live : target ip = 1)
    (bank : Live u ctx r l (word layout 56) rec (point ip layout raw acc))
    (post : CancelArrivalApply.Post u w ctx r (word layout 56) rec (point ip layout raw acc) d) :
    Effect t u w ctx r ip rec layout d.generation := by
  have out := CancelMovementResult.receipt h.movement op
  have hi := h.movement.hi
  have sep := h.movement.apart
  have endAt := h.movement.endAt
  have pos : (r+81).toNat = r.toNat+81 := u64_add_ofNat_toNat_noWrap (k:=81) (by omega)
  have start : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have gen : (ctx+240+19).toNat = (ctx+240).toNat+19 :=
    u64_add_ofNat_toNat_noWrap (k:=19) (by omega)
  have lo := h.movement.view.lo
  have stack := out.level
  rw [ite_eq_left live] at stack
  have lay := TickCounter.layout bank.cell.data bank.cell.size bank.cell.off
  have high := bank.high
  refine ⟨by rw [location,ite_eq_left live];exact post.record,
    by rw [depth,ite_eq_left live];have := post.level;omega,?_,?_,?_⟩
  · have event := post.trace
    rw [(CancelArrivalInput.record h op).2] at event
    simp only [payload,location,ite_eq_left live]
    exact event.trans (OwnerEmit.loggedTrace _ out.frame.quiet)
  · intro j ge lt
    exact post.keep j (by omega) (outsidePage lay (by unfold inSpanNat;omega))
      (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · intro j ge away page
    have outside := page live
    rw [bank.page] at outside
    exact (post.keep j (by omega) outside (by unfold inSpanNat;omega) away).trans
      (out.frame.keep j ge)

end Program.CancelArrivalFrame
