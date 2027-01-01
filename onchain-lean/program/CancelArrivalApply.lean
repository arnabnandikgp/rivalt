import CancelArrivalStamp

namespace Program.CancelArrivalApply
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

/-- A deferred position enters without a paired departure. Even a tick
that just became empty therefore advances its generation on entry. -/
def totals (b : Site) (d : Venue.Tick.Cell) (cap : Ptr) :=
  let old := entry b.raw b.loc.offset
  d.generation = old.generation + (if old.count = 0 then 1 else 0) ∧
  d.count = old.count+1 ∧ d.q = old.q+b.x.q ∧ d.weight = old.weight+b.x.weight ∧
  d.cash = old.cash+b.x.cash ∧ d.whole = old.whole+b.x.cash/Portfolio.unit ∧
  d.q.natAbs ≤ cap.toNat ∧ d.count < 2^32 ∧ d.generation < 2^64 ∧ Venue.Tick.backed d = true

structure Post (s t : SvmState) (ctx r cap : Ptr) (rec : Raw) (b : Site)
    (d : Venue.Tick.Cell) : Prop where
  allowed : accepted b cap d
  delta : totals b d cap
  siblings : DepartureReceipt.neighbors b d
  data : BytesAt t b.p (Venue.Tick.writeCell b.raw b.loc d).data
  record : BytesAt t r (update rec (stamp b d)).data
  level : t.stackSp.toNat+408 = s.stackSp.toNat
  trace : traceOf t = traceOf (OwnerTriple.logged s [log rec b d (s.readU64 (r+108)+1)])
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → TickPatch.outside b.p b.loc.offset j →
    ¬ inSpanNat (ctx+240+19) 8 j → ¬ inSpanNat (r+81) 27 j → t.mem j = s.mem j

variable (h : Live s ctx r l cap rec b)
include h

theorem routed :
    CancelArrival.finish ctx r l s = .ok () t ↔
    ∃ u v, Tick.arrive b.p (ctx+240) cap false s = .ok () u ∧
      CancelArrival.emit r (ctx+240) (s.readU64 (r+108)+1) u = .ok () v ∧
      memcpy (r+81) (ctx+240) 27 v = .ok () t := by
  rw [CancelArrivalStamp.finish,bind_ok_iff]
  constructor
  · rintro ⟨⟨⟩,v,op,copy⟩
    rw [CancelArrivalRoute.route h] at op
    obtain ⟨⟨⟩,u,enter,emit⟩ := (bind_ok_iff ..).mp op
    exact ⟨u,v,enter,emit,copy⟩
  · rintro ⟨u,v,enter,emit,copy⟩
    refine ⟨(),v,?_,copy⟩
    rw [CancelArrivalRoute.route h]
    exact (bind_ok_iff ..).mpr ⟨(),u,enter,emit⟩

theorem save (post : TickArrival.Post s u b.p (ctx+240) b.loc b.raw d) (next : Ptr) :
    ∃ v t, CancelArrival.emit r (ctx+240) next u = .ok () v ∧
      memcpy (r+81) (ctx+240) 27 v = .ok () t ∧
      Saved u t r rec (stamp b d) (log rec b d next) 184 := by
  obtain ⟨v,op,event⟩ := CancelArrivalRoute.emitted h post next
  obtain ⟨record,member⟩ := CancelArrivalRoute.member h post
  have room := h.depth
  have lev := post.level
  have stack : v.stackSp.toNat+184 = u.stackSp.toNat := by
    rw [CancelArrivalEvent.level op,u64_sub_toNat_noWrap (by change 184 ≤ u.stackSp.toNat;omega),
      show (184:Ptr).toNat = 184 by rfl]
    omega
  obtain ⟨t,copy,out⟩ := CancelArrivalStamp.stampAfter record member.data member.length event stack
  exact ⟨v,t,op,copy,out⟩

theorem decision :
    (∃ t, CancelArrival.finish ctx r l s = .ok () t) ↔ ∃ d, accepted b cap d := by
  constructor
  · rintro ⟨t,ok⟩
    obtain ⟨u,_,enter,_⟩ := (routed h).mp ok
    exact (TickArrival.decision h.cell (stay:=false) (by intro impossible;contradiction)).mp ⟨u,enter⟩
  · intro yes
    obtain ⟨u,enter⟩ := (TickArrival.decision h.cell (stay:=false) (by intro impossible;contradiction)).mpr yes
    obtain ⟨_,_,post⟩ := TickArrival.receipt h.cell (stay:=false) (by intro impossible;contradiction) enter
    obtain ⟨v,t,op,copy,_⟩ := save h post (s.readU64 (r+108)+1)
    exact ⟨t,(routed h).mpr ⟨u,v,enter,op,copy⟩⟩

theorem receipt (ok : CancelArrival.finish ctx r l s = .ok () t) :
    ∃ d, Post s t ctx r cap rec b d := by
  obtain ⟨u,v,enter,emit,copy⟩ := (routed h).mp ok
  obtain ⟨d,yes,post⟩ := TickArrival.receipt h.cell (stay:=false) (by intro impossible;contradiction) enter
  obtain ⟨w,z,op,run,saved⟩ := save h post (s.readU64 (r+108)+1)
  rw [emit] at op
  cases op
  rw [copy] at run
  cases run
  have level := post.level
  have lev := saved.level
  have sep := h.apart
  have bound := h.fit
  have low := h.cell.lo
  have high := h.cell.sep
  have pos : (r+81).toNat = r.toNat+81 := u64_add_ofNat_toNat_noWrap (k:=81) (by omega)
  refine ⟨d,yes,?_,?_,?_,saved.record,by omega,
    saved.trace.trans (OwnerEmit.loggedTrace _ post.trace),?_⟩
  · simpa only [totals,and_true] using Venue.Tick.insertion yes.2.2
  · exact fun _ off ne => TickRevisit.neighbor h.cell.size h.cell.off off ne d
  · exact FundEvent.move post.data
      (fun j ge _ => saved.keep j (by omega) (by unfold inSpanNat;omega))
  · intro j ge away generation record
    exact (saved.keep j (by omega) record).trans (post.keep j ge away generation)

end Program.CancelArrivalApply
