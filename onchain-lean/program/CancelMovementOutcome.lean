import CancelMovementVisit

namespace Program.CancelMovementOutcome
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

theorem outcome (pre : View s ctx extra prior) (hi : ctx.toNat+424 ≤ 0x400000000)
    (room : 224 ≤ s.stackSp.toNat) (out : Prepared s t ctx a l ip layout)
    (find : lookup ctx r ip t = .ok () u) : Outcome s u ctx ip layout extra prior := by
  have f := PlacementBefore.frame out.built hi
  have start := PlacementMemberKeep.below f pre.lo
  have now := PlacementMemberKeep.view pre hi f
  have level := f.level
  by_cases active : kind ip = 1
  · rw [lookup,ite_eq_left active] at find
    rw [cost,ite_eq_left active] at level
    obtain ⟨dest,v,op,rfl⟩ := CancelMovementPlan.visited.mp find
    obtain ⟨k,raw,page⟩ := PlacementTickPage.page now (by omega) op
    obtain ⟨fr,stack,index,found⟩ := pageFrame now hi page (out.live active).2
    exact ⟨⟨Nat.le_trans fr.stack start.stack,fun j ge =>
        (fr.keep j ge).trans (start.keep j ge),fr.quiet.trans start.quiet⟩,
      by rw [depth,ite_eq_left active];omega,index.trans out.index,
      fun quiet => (quiet active).elim,fun _ => ⟨k,raw,found⟩⟩
  · rw [lookup,ite_eq_right active] at find
    have same : u = t := ((pure_ok_iff ..).mp find).2
    subst u
    rw [cost,ite_eq_right active] at level
    exact ⟨start,by rw [depth,ite_eq_right active];exact level,out.index,
      fun _ => ⟨out.idle active,now⟩,fun live => (active live).elim⟩

theorem preservedSequence (fr : Below s u ctx) (apart : ctx.toNat+424 ≤ r.toNat)
    (endAt : r.toNat+124 ≤ 2^64) :
    u.readU64 (r+108) = s.readU64 (r+108) := by
  have pos : (r+108).toNat = r.toNat+108 := u64_add_ofNat_toNat_noWrap (k:=108) (by omega)
  exact MemBytes.readU64_of_mem_eq (by omega) (fun z ge _ => fr.keep z (by omega))

variable (h : Source s ctx a ip) (scale : s.readU64 (l+46) = word layout 46)
    (pre : View s ctx extra prior) (hi : ctx.toNat+424 ≤ 0x400000000)
    (room : 224 ≤ s.stackSp.toNat) (apart : ctx.toNat+424 ≤ r.toNat)
    (endAt : r.toNat+124 ≤ 2^64)
include h scale pre hi room apart endAt

theorem result :
    plan ctx r a l s = .ok () u ↔
      capacity s r ∧ ∃ t, prepare ctx a l s = .ok () t ∧
        lookup ctx r ip t = .ok () u ∧ Outcome s u ctx ip layout extra prior := by
  rw [CancelMovementPlan.result h scale]
  constructor
  · rintro ⟨t,op,prep,find,good⟩
    have out := outcome pre hi room prep find
    exact ⟨by rwa [capacity,← preservedSequence out.frame apart endAt],t,op,find,out⟩
  · rintro ⟨good,t,op,find,out⟩
    exact ⟨t,op,CancelMovementMember.prepared h scale op,find,
      by rwa [capacity,preservedSequence out.frame apart endAt]⟩

/-- Admission leaves exactly the page lookup for the newly indexed case.
No page premise is required for another pending order or zero lots. -/
theorem admittedPlan :
    (∃ u, plan ctx r a l s = .ok () u) ↔
    admitted ip layout ∧ capacity s r ∧
      (kind ip = 1 → ∀ t, prepare ctx a l s = .ok () t →
        ∃ dest v, Tick.page ctx r (ctx+240) t = .ok dest v) := by
  constructor
  · rintro ⟨u,run⟩
    obtain ⟨good,t,prep,find,_⟩ := (result h scale pre hi room apart endAt).mp run
    refine ⟨(CancelMovementMember.decision h scale).1.mp ⟨t,prep⟩,good,?_⟩
    intro active v op
    rw [op] at prep
    cases prep
    rw [lookup,ite_eq_left active] at find
    obtain ⟨dest,w,page,_⟩ := CancelMovementPlan.visited.mp find
    exact ⟨dest,w,page⟩
  · rintro ⟨yes,good,call⟩
    obtain ⟨t,prep⟩ := (CancelMovementMember.decision h scale).1.mpr yes
    have found : ∃ u, lookup ctx r ip t = .ok () u := by
      by_cases active : kind ip = 1
      · obtain ⟨dest,v,page⟩ := call active t prep
        rw [lookup,ite_eq_left active]
        exact ⟨_,CancelMovementPlan.visited.mpr ⟨dest,v,page,rfl⟩⟩
      · rw [lookup,ite_eq_right active]
        exact ⟨t,rfl⟩
    obtain ⟨u,find⟩ := found
    exact ⟨u,(result h scale pre hi room apart endAt).mpr ⟨good,t,prep,find,
      outcome pre hi room (CancelMovementMember.prepared h scale prep) find⟩⟩

end Program.CancelMovementOutcome
