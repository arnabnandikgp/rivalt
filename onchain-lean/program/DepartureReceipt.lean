import DepartureRoute

namespace Program.DepartureReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open TickPath (Site)
open FundBuffer (Source)
open TickHandoff (outsidePage)
open CollectSequence (bind)
variable {s t u : SvmState} {ctx r next : Ptr} {a : Site} {record loc : Bytes}
    {d : Venue.Tick.Cell}
open DepartureRoute (Input event allowed)
open TickCell (entry occupied)

def balanced (a : Site) (d : Venue.Tick.Cell) :=
  let old := entry a.raw a.loc.offset
  d.generation = old.generation ∧ d.count+1 = old.count ∧
  d.q + a.x.q = old.q ∧ d.weight + a.x.weight = old.weight ∧
  d.cash + a.x.cash = old.cash ∧ d.whole + a.x.cash/Portfolio.unit = old.whole ∧
  Venue.Tick.backed d = true

def neighbors (a : Site) (d : Venue.Tick.Cell) :=
  ∀ j, j < 64 → a.loc.offset ≠ j →
    entry (Venue.Tick.writeCell a.raw a.loc d) j = entry a.raw j ∧
      (occupied (Venue.Tick.writeCell a.raw a.loc d) j ↔ occupied a.raw j)

structure Post (s t : SvmState) (a : Site) (d : Venue.Tick.Cell) (log : Bytes) : Prop where
  data : BytesAt t a.p (Venue.Tick.writeCell a.raw a.loc d).data
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → TickPatch.outside a.p a.loc.offset j →
    t.mem j = s.mem j
  trace : traceOf t = traceOf (OwnerTriple.logged s [log])
  delta : balanced a d
  siblings : neighbors a d

theorem decision (h : Input s ctx r a record loc) (next : Ptr) :
    (∃ t, PlacementDeparture.movement ctx r next s = .ok () t) ↔
      ∃ d, allowed s ctx a d := by
  rw [DepartureRoute.route h]
  constructor
  · rintro ⟨t,run⟩
    obtain ⟨_,v,op,_⟩ := (bind_ok_iff ..).mp run
    exact (TickDeparture.decision h.old).mp ⟨v,op⟩
  · intro yes
    obtain ⟨v,op⟩ := (TickDeparture.decision h.old).mpr yes
    obtain ⟨_,_,post⟩ := TickDeparture.receipt h.old op
    obtain ⟨u,log,_⟩ := DepartureRoute.emit h post next
    exact ⟨u,(bind_ok_iff ..).mpr ⟨(),v,op,log⟩⟩

theorem receipt (h : Input s ctx r a record loc)
    (ok : PlacementDeparture.movement ctx r next s = .ok () t) :
    ∃ d, allowed s ctx a d ∧ Post s t a d (event record loc a next) := by
  rw [DepartureRoute.route h] at ok
  obtain ⟨_,v,op,log⟩ := (bind_ok_iff ..).mp ok
  obtain ⟨cell,yes,post⟩ := TickDeparture.receipt h.old op
  obtain ⟨u,out,wrote⟩ := DepartureRoute.emit h post next
  rw [out] at log
  cases log
  have low := h.old.lo
  have high := h.old.sep
  have level := post.level
  obtain ⟨before,after,count,q,w,cash,whole⟩ := Venue.Tick.removal yes.2.2.1
  refine ⟨cell,yes,⟨FundEvent.move post.data (fun j ge _ => wrote.keep j (by omega)),
    fun j ge sep => (wrote.keep j (by omega)).trans (post.keep j ge sep),
    wrote.trace.trans (OwnerEmit.loggedTrace _ post.trace),
    ⟨after.trans before.symm,count,q,w,cash,whole,yes.2.2.2⟩,?_⟩⟩
  exact fun _ other ne => TickRevisit.neighbor h.old.size h.old.off other ne cell

end Program.DepartureReceipt
