import CancelArrivalInput

namespace Program.CancelArrivalRule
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

def Inserted (e : Governance.Env) (extra : List Raw) (ip rec layout raw : Raw) (d : Venue.Tick.Cell) :=
  ∃ old, Venue.Tick.find e layout (shard rec) (site ip layout) extra = some (raw,old) ∧
    TickInspect.valid old (origin ip).q ∧
    Venue.Tick.insert old (origin ip) (word layout 56).toNat false = some d

def Allowed (e : Governance.Env) (extra : List Raw) (ip rec layout : Raw) :=
  Valid ip layout ∧ word rec 108 ≠ 0xffffffffffffffff ∧
    (target ip = 1 → ∃ raw d, Inserted e extra ip rec layout raw d)

theorem host (valid : Valid ip layout) (live : target ip = 1) :
    Inserted e extra ip rec layout raw d ↔
      (∃ k, Match e ip rec layout raw extra k) ∧
      TickArrival.accepts raw (site ip layout).offset (origin ip) (word layout 56) false d := by
  have off : (site ip layout).offset < 64 := (Venue.Tick.splitTick ..).1
  have range := (valid.2 live).2
  constructor
  · rintro ⟨old,find,check,insert⟩
    simp only [Venue.Tick.find,Option.bind_eq_bind,Option.bind_eq_some_iff,Option.some.injEq,Prod.mk.injEq,
      Option.pure_def] at find
    obtain ⟨k,key,row,sel,cell,page,rfl,rfl⟩ := find
    obtain ⟨header,bit,rfl⟩ := (TickCell.host range off _).mp page
    exact ⟨⟨k,key,sel,header⟩,bit,check,insert⟩
  · rintro ⟨⟨k,key,sel,header⟩,bit,check,insert⟩
    have page : Venue.Tick.page e layout (shard rec) (site ip layout) raw =
        some (entry raw (site ip layout).offset) :=
      (TickCell.host range off _).mpr ⟨header,bit,rfl⟩
    exact ⟨_,by simp [Venue.Tick.find,key,sel,page],check,insert⟩

theorem matchAt (valid : Valid ip layout) (live : target ip = 1)
    (hit : Match e ip rec layout raw extra k) (acc : Ptr) :
    (∃ d, accepted (point ip layout raw acc) (word layout 56) d) ↔
      ∃ row d, Inserted e extra ip rec layout row d := by
  constructor
  · rintro ⟨d,yes⟩
    exact ⟨raw,d,(host valid live).mpr ⟨⟨k,hit⟩,yes⟩⟩
  · rintro ⟨row,d,ins⟩
    obtain ⟨⟨k',key,sel,_⟩,yes⟩ := (host valid live).mp ins
    have keys := Option.some.inj (key.symm.trans hit.1)
    subst k'
    have rows := Option.some.inj (sel.symm.trans hit.2.1)
    subst row
    exact ⟨d,yes⟩

variable (h : Input s t ctx r a l e ip rec layout held extra prior)
include h

theorem idle (op : CancelMovement.plan ctx r a l t = .ok () u) (off : target ip ≠ 1) :
    ∃ w, CancelArrival.finish ctx r l u = .ok () w ∧
      Saved u w r rec (target ip :: Creation.zeros 26)
        (PlaceMovement.event rec.data (word rec 108+1).toNat) 112 := by
  have out := CancelMovementResult.receipt h.movement op
  obtain ⟨record,seq⟩ := CancelArrivalInput.record h op
  have space := h.depth
  have stack := out.level
  rw [ite_eq_right off] at stack
  rw [← seq]
  exact CancelArrivalStamp.idle record (by rw [out.index];exact off) (out.idle off).1 rfl (by omega) l

theorem planned (op : CancelMovement.plan ctx r a l t = .ok () u) :
    (∃ w, CancelArrival.finish ctx r l u = .ok () w) ↔
      (target ip = 1 → ∃ raw d, Inserted e extra ip rec layout raw d) := by
  by_cases live : target ip = 1
  · obtain ⟨_,_,raw,acc,_,_,hit,_,input⟩ := CancelArrivalInput.selected h op live
    rw [CancelArrivalApply.decision input,matchAt
      (CancelMovementResult.receipt h.movement op).valid live hit acc]
    exact ⟨fun yes _ => yes,fun yes => yes live⟩
  · obtain ⟨w,ok,_⟩ := idle h op live
    exact iff_of_true ⟨w,ok⟩ (fun yes => (live yes).elim)

theorem decision :
    (∃ w, CancelArrival.run ctx r a l t = .ok () w) ↔ Allowed e extra ip rec layout := by
  have seq : t.readU64 (r+108) = word rec 108 := OwnerRead.wordAt h.record 108 (by rw [h.size];decide)
  constructor
  · rintro ⟨w,ok⟩
    obtain ⟨⟨⟩,u,op,finish⟩ := (bind_ok_iff ..).mp ok
    have out := CancelMovementResult.receipt h.movement op
    exact ⟨out.valid,by rw [← seq];exact out.seq,(planned h op).mp ⟨w,finish⟩⟩
  · rintro ⟨valid,next,ready⟩
    have page : target ip = 1 → CancelMovementPage.Accepts e ip rec layout extra := by
      intro live
      obtain ⟨raw,d,ins⟩ := ready live
      obtain ⟨⟨k,hit⟩,_⟩ := (host valid live).mp ins
      exact ⟨k,raw,hit⟩
    obtain ⟨u,op⟩ := (CancelMovementPage.decision h.movement h.service).mpr
      ⟨valid,by rw [capacity,seq];exact next,page⟩
    obtain ⟨w,finish⟩ := (planned h op).mpr ready
    exact ⟨w,(bind_ok_iff ..).mpr ⟨(),u,op,finish⟩⟩

end Program.CancelArrivalRule
