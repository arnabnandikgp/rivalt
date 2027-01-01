import CancelArrivalApply

namespace Program.CancelArrivalInput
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

/-- The serialized caller discharges the ordering of the selected account
relative to the fixed record. Other remaining accounts can be interleaved. -/
structure Input (s t : SvmState) (ctx r a l : Ptr) (e : Governance.Env)
    (ip rec layout : Raw) (held : Ptr) (extra : List Raw) (prior : List Key) : Prop where
  movement : CancelMovementResult.Input s t ctx r a l ip layout held extra prior
  record : BytesAt t r rec.data
  size : rec.data.length = 124
  depth : 632 ≤ t.stackSp.toNat
  cap : t.readU64 (l+56) = word layout 56
  low : ctx.toNat+424 ≤ l.toNat
  top : l.toNat+64 ≤ 2^64
  service : target ip = 1 → Runtime t ctx r a l e ip rec layout extra
  apart : ∀ v raw acc, CancelMovement.prepare ctx a l t = .ok () v →
    TickVisit.Selected v ctx extra raw acc → raw.data.length = 4393 →
    r.toNat+124 ≤ (dataPtr acc).toNat

def point (ip layout raw : Raw) (acc : Ptr) : Site :=
  ⟨dataPtr acc,raw,site ip layout,origin ip⟩

def Match (e : Governance.Env) (ip rec layout raw : Raw) (extra : List Raw) (k : Key) :=
  Venue.Tick.pageKey e layout (shard rec) (site ip layout) = some k ∧
    RiskWire.lookup extra k = some raw ∧ TickHeader.accepts e raw layout (shard rec) (site ip layout)

theorem fits (view : View v ctx extra prior) (window : CancelMovementPage.Window v ctx extra)
    (picked : TickVisit.Selected v ctx extra raw acc) (size : raw.data.length = 4393) :
    (dataPtr acc).toNat+4393 < 2^64 := by
  have im : GovernInput.Image (input v) acc raw := by
    obtain ⟨idx,w,item,frame,op⟩ := picked
    obtain ⟨addr,run,image⟩ := CollectTable.read (CollectView.advance view frame).tab item
    rw [op] at run
    cases run
    have lo := view.lo
    have hi := view.hi
    exact CollectTable.moved (fun j high => (frame.keep j (by omega)).symm) image
  have endAt := window raw acc size picked im
  have pos : (dataPtr acc).toNat = acc.toNat+88 :=
    u64_add_ofNat_toNat_noWrap (k:=88) (by omega)
  omega

variable (h : Input s t ctx r a l e ip rec layout held extra prior)
    (op : CancelMovement.plan ctx r a l t = .ok () u)
include h op

theorem record : Record u ctx r rec ∧ u.readU64 (r+108) = word rec 108 := by
  have out := CancelMovementResult.receipt h.movement op
  have sep := h.movement.apart
  have hi := h.movement.hi
  have low := h.movement.view.lo
  have level := out.frame.stack
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have data := FundEvent.move h.record (fun j ge _ => out.frame.keep j (by omega))
  exact ⟨⟨data,h.size,by omega,by omega⟩,OwnerRead.wordAt data 108 (by rw [h.size];decide)⟩

theorem selected (live : target ip = 1) :
    ∃ v k raw acc, CancelMovement.prepare ctx a l t = .ok () v ∧
      TickVisit.Selected v ctx extra raw acc ∧ Match e ip rec layout raw extra k ∧
      Arrival u ctx ip layout extra prior k raw ∧
      Live u ctx r l (word layout 56) rec (point ip layout raw acc) := by
  have out := CancelMovementResult.receipt h.movement op
  have level := out.level
  rw [ite_eq_left live] at level
  have space := h.depth
  obtain ⟨v,k,raw,acc,prep,answer,header,picked,addr,hit⟩ :=
    CancelMovementPage.routed h.movement (h.service live) live op
  have bank := CancelMovementPage.ready h.movement (h.service live) live prep
  have input := CancelMovementVisit.ready hit h.movement.hi (by omega)
  have high := hit.high
  rw [addr] at input high
  have low := h.low
  have top := h.top
  have pos : (l+56).toNat = l.toNat+56 := u64_add_ofNat_toNat_noWrap (k:=56) (by omega)
  have same : u.readU64 (l+56) = t.readU64 (l+56) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => out.frame.keep j (by omega))
  exact ⟨v,k,raw,acc,prep,picked,⟨answer,hit.selected,header⟩,hit,
    ⟨(record h op).1,input,hit.marked,addr,high,fits bank.view bank.window picked hit.size,
      by omega,h.apart v raw acc prep picked hit.size,same.trans h.cap⟩⟩

end Program.CancelArrivalInput
