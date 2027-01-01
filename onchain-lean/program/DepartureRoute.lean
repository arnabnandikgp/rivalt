import DepartureEvent
import TickAccounting
import TickRevisit

namespace Program.DepartureRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open TickPath (Site)
open FundBuffer (Source)
open TickHandoff (outsidePage)
open CollectSequence (bind)
variable {s t u : SvmState} {ctx r next : Ptr} {a : Site} {record loc : Bytes}
    {d : Venue.Tick.Cell}

/-- The old page, cell and location have been resolved. The page may
be empty, stale, or fail to cover the member. The record precedes it. -/
structure Input (s : SvmState) (ctx r : Ptr) (a : Site) (record loc : Bytes) : Prop where
  old : TickBody.Input s a.p (ctx+240) a.loc.offset a.raw a.x
  member : ReleaseMember.Image s (ctx+240) loc a.x
  page : s.readU64 (ctx+416) = a.p
  range : 17179869184 ≤ a.p.toNat ∧ a.p.toNat+4393 < 2^64
  space : 408 ≤ s.stackSp.toNat
  source : Source s r record
  size : record.length = 124
  sep : r.toNat+124 ≤ a.p.toNat

def allowed (s : SvmState) (ctx : Ptr) (a : Site) (d : Venue.Tick.Cell) :=
  TickDeparture.accepts a.raw a.loc.offset a.x (s.readU64 (ctx+240+19)).toNat d

def event (record loc : Bytes) (a : Site) (next : Ptr) :=
  DepartureEvent.event record (Venue.Release.memberLog loc a.x) next.toNat

theorem route (h : Input s ctx r a record loc) (next : Ptr) :
    PlacementDeparture.movement ctx r next s =
      (Tick.depart a.p (ctx+240) >>= fun _ => PlacementDeparture.emit r (ctx+240) next) s := by
  have tag := (ReleaseMember.log h.member).2.1
  have get : loadU8 ctx 240 s = .ok 1 s := by
    rw [← beq_iff_eq.mp tag];rfl
  have ptr : loadU64 ctx 416 s = .ok a.p s := by rw [← h.page];rfl
  rw [PlacementDeparture.movement,bind get,ite_eq_left (by decide),bind ptr,
    bind (inputAddr_ok (room := 4393) h.range.1 h.range.2 s)]

theorem absent (no : s.readU8 (ctx+240) ≠ 1) (r next : Ptr) :
    PlacementDeparture.movement ctx r next s = PlaceExit.movement r next s := by
  have get : loadU8 ctx 240 s = .ok (s.readU8 (ctx+240)) s := rfl
  rw [PlacementDeparture.movement,bind get,ite_eq_right (mt beq_iff_eq.mp no)]

theorem emit (h : Input s ctx r a record loc) (post : TickDeparture.Post s t a.p a.loc a.raw d)
    (next : Ptr) :
    ∃ u, PlacementDeparture.emit r (ctx+240) next t = .ok () u ∧
      GovernEmit.Emits t u (event record loc a next) := by
  have lay := TickCounter.layout h.old.data h.old.size h.old.off
  have lo := h.old.lo
  have sep := h.old.sep
  have endAt := post.level
  have top := h.space
  have keep (j : Ptr) (ge : s.stackSp.toNat ≤ j.toNat) (lt : j.toNat < a.p.toNat) :
      t.mem j = s.mem j := post.keep j ge (outsidePage lay (by unfold inSpanNat;omega))
  have member := ReleaseMember.move (t:=t) h.member (by omega)
    (fun j ge lt => keep j (by omega) (by omega))
  have src : Source t r record := by
    have low := h.source.above
    have cap := h.sep
    have len := h.size
    exact ⟨FundEvent.move h.source.image (fun j ge lt => keep j (by omega) (by omega)),by omega⟩
  obtain ⟨eq,_,image,len⟩ := ReleaseMember.log member
  rw [event,eq]
  exact DepartureEvent.emit src (Nat.le_of_eq h.size.symm) image len (by omega) next

end Program.DepartureRoute
