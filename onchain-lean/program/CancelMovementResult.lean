import CancelMovementOutcome

namespace Program.CancelMovementResult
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

/-- The scale and signed page range are checked only on actual entry.
Fractional backing is unchanged and was checked on the initial load. -/
def Valid (ip layout : Raw) :=
  TickMemberFunds.allowed (word ip 45) (word ip 149) ∧
    (target ip = 1 → (0 < (word layout 46).toNat ∧ (word layout 46).toNat ≤ 10^15) ∧
      TickLocate.valid (site ip layout))

theorem eligible (ip layout : Raw) :
    admitted ip layout ↔ TickMemberFunds.allowed (word ip 45) (word ip 149) ∧
      (kind ip = 1 → (0 < (word layout 46).toNat ∧ (word layout 46).toNat ≤ 10^15) ∧
        TickLocate.valid (site ip layout)) := by
  rw [admitted,Eligible,PlacementMemberSource.Sized,TickMemberImage.LocationOK,kind,
    TickMemberTag.indexed,site,origin]
  cases orders ip <;> by_cases flat : (leg ip).q = 0 <;> simp [flat,and_comm,and_left_comm,and_assoc]

theorem idleImage (ip : Raw) (off : kind ip ≠ 1) :
    idleBytes ip = kind ip :: Creation.zeros 26 := by
  unfold kind TickMemberTag.tag at *
  unfold idleBytes
  split
  · rfl
  · next none =>
    rw [ite_eq_right none] at off
    split
    · rfl
    · next nz => rw [ite_eq_right nz] at off;exact (off rfl).elim

theorem sameArrival (hit : Arrival u ctx (changed ip held) layout extra prior k raw)
    (eq : origin (changed ip held) = origin ip) :
    Arrival u ctx ip layout extra prior k raw := by
  have mark := hit.marked
  rw [site,eq] at mark
  exact ⟨hit.view,hit.selected,hit.size,hit.high,hit.data,mark⟩

structure Receipt (t u : SvmState) (ctx r : Ptr) (ip layout : Raw)
    (extra : List Raw) (prior : List Key) : Prop where
  positive : 0 < count ip
  before : kind ip = 2
  valid : Valid ip layout
  seq : capacity t r
  frame : Below t u ctx
  level : u.stackSp.toNat+(if target ip = 1 then 224 else 0) = t.stackSp.toNat
  index : u.readU8 (ctx+240) = target ip
  idle : target ip ≠ 1 →
    BytesAt u (ctx+240) (target ip :: Creation.zeros 26) ∧ View u ctx extra prior
  live : target ip = 1 → ∃ k raw, Arrival u ctx ip layout extra prior k raw

structure Input (s t : SvmState) (ctx r a l : Ptr) (ip layout : Raw) (held : Ptr)
    (extra : List Raw) (prior : List Key) : Prop where
  source : Source s ctx a ip
  change : CancelSlot.change (a+53) held s = .ok () t
  scale : t.readU64 (l+46) = word layout 46
  view : View t ctx extra prior
  hi : ctx.toNat+424 ≤ 0x400000000
  room : 224 ≤ t.stackSp.toNat
  apart : ctx.toNat+424 ≤ r.toNat
  endAt : r.toNat+124 ≤ 2^64

variable (h : Input s t ctx r a l ip layout held extra prior)
include h

theorem valid : admitted (changed ip held) layout ↔ Valid ip layout := by
  obtain ⟨_,_,eq,same⟩ := CancelMovementBranch.mapping h.source.data h.source.size h.change
  obtain ⟨_,_,cash,fraction⟩ := preserved h.source.size held
  rw [eligible,Valid,cash,fraction,eq,site,site,same]

theorem admittedPlan :
    (∃ u, plan ctx r a l t = .ok () u) ↔
      Valid ip layout ∧ capacity t r ∧
        (target ip = 1 → ∀ v, prepare ctx a l t = .ok () v →
          ∃ dest w, Tick.page ctx r (ctx+240) v = .ok dest w) := by
  have src := CancelMovementSlot.source h.source h.change
  have eq := (CancelMovementBranch.mapping h.source.data h.source.size h.change).2.2.1
  rw [CancelMovementOutcome.admittedPlan src h.scale h.view h.hi h.room h.apart h.endAt,
    valid h,eq]

theorem receipt (ok : plan ctx r a l t = .ok () u) :
    Receipt t u ctx r ip layout extra prior := by
  have src := CancelMovementSlot.source h.source h.change
  obtain ⟨pos,old,eq,same⟩ := CancelMovementBranch.mapping h.source.data h.source.size h.change
  obtain ⟨seq,v,op,_,out⟩ :=
    (CancelMovementOutcome.result src h.scale h.view h.hi h.room h.apart h.endAt).mp ok
  have gate := (valid h).mp ((CancelMovementMember.decision src h.scale).1.mp ⟨v,op⟩)
  refine ⟨pos,old,gate,seq,out.frame,?_,out.index.trans eq,?_,?_⟩
  · rw [← eq];exact out.level
  · intro off
    have quiet : kind (changed ip held) ≠ 1 := by rw [eq];exact off
    obtain ⟨bytes,view⟩ := out.idle quiet
    rw [idleImage _ quiet,eq] at bytes
    exact ⟨bytes,view⟩
  · intro live
    obtain ⟨key,row,hit⟩ := out.live (eq.trans live)
    exact ⟨key,row,sameArrival hit same⟩

end Program.CancelMovementResult
