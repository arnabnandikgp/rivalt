import CancelArrivalEvent

namespace Program.CancelArrivalRoute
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

/-- The record precedes any selected page. Its current sequence is read
before the movement. Only the 27 bytes starting at +81 will be stamped. -/
structure Record (s : SvmState) (ctx r : Ptr) (rec : Raw) : Prop where
  data : BytesAt s r rec.data
  size : rec.data.length = 124
  low : s.stackSp.toNat ≤ (ctx+240).toNat
  sep : (ctx+240).toNat+83 ≤ r.toNat

structure Live (s : SvmState) (ctx r l cap : Ptr) (rec : Raw) (b : Site) : Prop where
  record : Record s ctx r rec
  cell : TickBody.Input s b.p (ctx+240) b.loc.offset b.raw b.x
  marked : Mark s (ctx+240) b.loc b.x
  page : s.readU64 (ctx+416) = b.p
  high : 0x400000000 ≤ b.p.toNat
  fit : b.p.toNat+4393 < 2^64
  depth : 408 ≤ s.stackSp.toNat
  apart : r.toNat+124 ≤ b.p.toNat
  limit : s.readU64 (l+56) = cap

def accepted (b : Site) (cap : Ptr) (d : Venue.Tick.Cell) :=
  TickArrival.accepts b.raw b.loc.offset b.x cap false d

def stamp (b : Site) (d : Venue.Tick.Cell) := Venue.Tick.location b.loc d.generation

def log (rec : Raw) (b : Site) (d : Venue.Tick.Cell) (next : Ptr) :=
  CancelArrivalEvent.event rec.data (Venue.Release.memberLog (stamp b d) b.x) next.toNat

theorem absent (no : s.readU8 (ctx+240) ≠ 1) (r l next : Ptr) :
    CancelArrival.move ctx r l next s = PlaceExit.movement r next s := by
  have get : loadU8 ctx 240 s = .ok (s.readU8 (ctx+240)) s := rfl
  rw [CancelArrival.move,bind get,ite_eq_right (mt beq_iff_eq.mp no)]

variable (h : Live s ctx r l cap rec b)
include h

theorem route (next : Ptr) :
    CancelArrival.move ctx r l next s =
      (Tick.arrive b.p (ctx+240) cap false >>= fun _ => CancelArrival.emit r (ctx+240) next) s := by
  have tag := LaneCashMarked.tag h.marked
  have get : loadU8 ctx 240 s = .ok 1 s := by rw [← tag];rfl
  have ptr : loadU64 ctx 416 s = .ok b.p s := by rw [← h.page];rfl
  have capRead : loadU64 l 56 s = .ok cap s := by rw [← h.limit];rfl
  rw [CancelArrival.move,bind get,ite_eq_left (by decide),bind ptr,
    bind (inputAddr_ok (room:=4393) h.high h.fit s),bind capRead]

theorem member (post : TickArrival.Post s t b.p (ctx+240) b.loc b.raw d) :
    Record t ctx r rec ∧ ReleaseMember.Image t (ctx+240) (stamp b d) b.x := by
  have fit := h.fit
  have lay := TickCounter.layout h.cell.data h.cell.size h.cell.off
  have low := h.record.low
  have sep := h.record.sep
  have apart := h.apart
  have len := h.record.size
  have depth := post.level
  have pos : (ctx+240+19).toNat = (ctx+240).toNat+19 :=
    u64_add_ofNat_toNat_noWrap (k:=19) (by omega)
  have mark : Mark t (ctx+240) b.loc b.x := by
    apply BankReleaseMark.copy h.marked (by omega)
    intro j ge lt out
    exact post.keep j (by omega) (outsidePage lay (by unfold inSpanNat;omega))
      (by unfold inSpanNat;omega)
  have im : BytesAt t r rec.data := by
    apply FundEvent.move h.record.data
    intro j ge lt
    exact post.keep j (by omega) (outsidePage lay (by unfold inSpanNat;omega))
      (by unfold inSpanNat;omega)
  exact ⟨⟨im,len,by omega,sep⟩,ReleaseMember.location mark.data post.generation (by omega),
    TickRecord.widthLocation ..,rfl,mark.fields,by omega,by omega⟩

theorem emitted (post : TickArrival.Post s t b.p (ctx+240) b.loc b.raw d) (next : Ptr) :
    ∃ u, CancelArrival.emit r (ctx+240) next t = .ok () u ∧
      GovernEmit.Emits t u (log rec b d next) := by
  obtain ⟨record,member⟩ := member h post
  obtain ⟨eq,_,image,len⟩ := ReleaseMember.log member
  have lo := record.low
  have sep := record.sep
  have level := post.level
  have space := h.depth
  rw [log,eq]
  exact CancelArrivalEvent.emit ⟨record.data,by omega⟩ (Nat.le_of_eq record.size.symm)
    image len (by omega) next

end Program.CancelArrivalRoute
