import PlacementSiteRuntime

namespace Program.PlacementSiteRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankTail (Tail rest)
open PlacementBankInput (rows slots)
open PlacementBankStep (Ready)
open AccountView (dataPtr)
open TickOldCell (saved)
open CollectTable (input)
open CollectView (View)
open CollectSequence (bind refused)
open Governance (field)
variable {s t u v w z : SvmState} {p len height ctx r a l acc : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {rec layout raw ip : Raw} {k : Key} {prior : List Key} {n : Nat}
    {loc : Venue.Tick.Location}

open PlacementPageSlot (Slot)
open TickPriorPage (loaded)
open TickInspect (signLot)

open PlacementMemberDecision (kind Valid Built)
open TickMemberRead (orders)
open TickMemberWeight (member)
open Venue.Release (leg)
open TickLocationImage (locationBytes)
open PlacementMemberSource (Source)

open PlacementSite (Data origin site shard Admitted)
open TickAddress (search buffer)
open TickPriorPage (matchesRecord)
open PlacementPageDecision (Eligible)
open TickBefore (indexed)

open PlacementSiteRuntime (Service Bank savedFrame)
open PlacementSiteRecord (Current)

def Present (e : Governance.Env) (ip rec layout : Raw) (extra : List Raw) :=
  ∃ k, Venue.Tick.pageKey e layout (shard rec) (site ip layout) = some k ∧
    Eligible e rec layout (site ip layout) extra k (leg ip).q (Wire.read rec.data 100 8)

def Receipt (s u : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr)
    (e : Governance.Env) (ip rec layout : Raw) (prior : List Key) :=
  ∃ k raw acc, Venue.Tick.pageKey e layout (shard rec) (site ip layout) = some k ∧
    RiskWire.lookup (rest s p xs) k = some raw ∧ Slot s p xs raw acc ∧
    TickOldCell.prior e rec layout (site ip layout) (rest s p xs) raw (leg ip).q
      (Wire.read rec.data 100 8) ∧
    u.readU64 (ctx+416) = dataPtr acc ∧ Image (input u) acc raw ∧
    View u ctx (rest s p xs) (k :: prior)

variable (bank : Bank s w p len xs ctx a r l e ip rec layout prior)
    (active : kind ip = 1) (good : Admitted ip rec layout)
    (built : Built w t ctx a l ip) (service : Service t ctx r e ip rec layout)
include bank active good built service

theorem inputs (answer : Venue.Tick.pageKey e layout (shard rec) (site ip layout) = some k) :
    TickVisit.Inputs (saved t ctx r) ctx r (ctx+240) e rec layout
      (site ip layout) (rest s p xs) prior k := by
  obtain ⟨_,_,view,id,data,bytes,room⟩ := savedFrame bank active good built
  have hi := bank.data.limit
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  exact ⟨view,by change 128 ≤ t.stackSp.toNat;omega,id,data,bank.data.high,bank.data.recSize,
    PlacementSite.market bank.data,bytes,by omega,(PlacementSite.live bank.data active good built).2.1,
    (PlacementSiteRuntime.key service).trans answer,
    fun _ op => PlacementSiteRuntime.bump service answer op⟩

variable (tail : Tail xs keys)
include tail

theorem selected (step : loaded ctx r (ctx+240) t = .ok () u) :
    Receipt s u p xs ctx e ip rec layout prior := by
  obtain ⟨⟨n,fr⟩,start,view,_,_,_,room⟩ := savedFrame bank active good built
  obtain ⟨addr,_,_,_,call,_⟩ := (TickPriorPage.cell ..).mp step
  obtain ⟨k,_,page⟩ := PlacementTickPage.page view (by change 128 ≤ t.stackSp.toNat;omega) call
  have answer := (PlacementSiteRuntime.key service).symm.trans page.returned
  have visit := inputs bank active good built service answer
  have off : (site ip layout).offset < 64 := (Venue.Tick.splitTick ..).1
  obtain ⟨raw,acc,hit,slot,valid,post⟩ :=
    PlacementPageDecision.accepted bank.wire tail fr bank.data.limit start off room visit step
  rw [(PlacementSite.live bank.data active good built).2.2.2,
    (PlacementSiteRecord.record bank.data active good built).2] at valid
  exact ⟨k,raw,acc,answer,hit,slot,valid,post⟩

theorem decision :
    (∃ u, loaded ctx r (ctx+240) t = .ok () u) ↔ Present e ip rec layout (rest s p xs) := by
  constructor
  · rintro ⟨u,ok⟩
    obtain ⟨k,raw,_,answer,hit,_,valid,_⟩ := selected bank active good built service tail ok
    exact ⟨k,answer,raw,hit,valid⟩
  · rintro ⟨k,answer,valid⟩
    obtain ⟨⟨n,fr⟩,start,_,_,_,_,room⟩ := savedFrame bank active good built
    have visit := inputs bank active good built service answer
    have off : (site ip layout).offset < 64 := (Venue.Tick.splitTick ..).1
    rw [PlacementPageDecision.decision bank.wire tail fr bank.data.limit start off room visit,
      (PlacementSite.live bank.data active good built).2.2.2,
      (PlacementSiteRecord.record bank.data active good built).2]
    exact valid

end Program.PlacementSiteRead
