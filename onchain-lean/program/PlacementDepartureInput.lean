import PlacementDepartureCoverage

namespace Program.PlacementDepartureInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankTail (Tail rest)
open PlacementBankInput (rows slots)
open PlacementBankStep (Ready)
open AccountView (dataPtr)
open CollectTable (input)
open CollectView (View)
open CollectSequence (bind refused)
open BankReleaseMark (Mark)
open PlacementMemberDecision (kind Built)
open PlacementSite (Data origin site Admitted)
open PlacementSiteRuntime (Bank)
open TickPriorPage (loaded)
open TickOldCell (saved)
open Venue.Release (leg)
variable {s t u v w z : SvmState} {p len ctx r a l acc : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {rec layout raw ip : Raw} {k : Key} {prior : List Key} {n : Nat}
    {loc : Venue.Tick.Location} {x : Venue.Tick.Member}

open PlacementSite (shard)
open PlacementPageSlot (Slot)
open TickCell (entry occupied)
open PlacementSiteRead (Receipt)
open PlacementSitePass (Rule Outcome)
open PlacementDepartureStamp (Stamp)

open PlacementDeparturePage (Match)
open PlacementChosen (Chosen cursor)
open PlacementTickPass (position)
variable {height i mask : Ptr}

open PlacementDepartureSpan (Span)
open PlacementPostingPrice (Amounts)
open PlacementRequestTerms (Valid)
open PlacementPostingSlot (number)
variable {retained total cost : Ptr} {msg : Bytes} {m : Nat}

open PlacementPackedTrailer (seeds rev ident)
open PlacementPackedCheck (Allowed)
open PlacementDepartureCarry (Carry)
open CollectMask (Tracked)
variable {ma : Raw} {extra : List Raw}

open PlacementDepartureCoverage (full required)
open PlacementDepartureSpan (span selected apart)
open TickPath (Site)
variable {d : Venue.Tick.Cell} {next : Ptr}

def point (ip layout raw : Raw) (acc : Ptr) : Site :=
  ⟨dataPtr acc,raw,site ip layout,origin ip⟩

def location (ip rec layout : Raw) :=
  Venue.Tick.location (site ip layout) (Wire.read rec.data 100 8)

def record (p len : Ptr) (xs : List SerializedAccSpec) := dataPtr (slots p xs len).exec

structure Input (s z : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr)
    (e : Governance.Env) (ip rec layout : Raw) : Prop where
  space : 408 ≤ z.stackSp.toNat
  low : z.stackSp.toNat ≤ ctx.toNat
  limit : ctx.toNat+424 ≤ 0x400000000
  high : 0x400000000 ≤ (record p len xs).toNat
  data : BytesAt z (record p len xs) rec.data
  size : rec.data.length = 124
  stamp : Stamp z ctx ip rec layout
  live : kind ip = 1 → ∃ raw acc, Match s p xs e ip rec layout raw acc ∧
    DepartureRoute.Input z ctx (record p len xs) (point ip layout raw acc)
      rec.data (location ip rec layout)

theorem received (stamp : Stamp z ctx ip rec layout) (active : kind ip = 1)
    (lo : z.stackSp.toNat ≤ ctx.toNat) (hi : ctx.toNat+424 ≤ 0x400000000)
    (space : 408 ≤ z.stackSp.toNat)
    (recordData : BytesAt z (record p len xs) rec.data) (size : rec.data.length = 124)
    (high : 0x400000000 ≤ (record p len xs).toNat)
    (page : Match s p xs e ip rec layout raw acc)
    (bound : Span p len xs acc 4393)
    (bytes : BytesAt z (dataPtr acc) raw.data)
    (ptr : z.readU64 (ctx+416) = dataPtr acc) :
    DepartureRoute.Input z ctx (record p len xs) (point ip layout raw acc)
      rec.data (location ip rec layout) := by
  have lead := bound.high
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  obtain ⟨mark,gen⟩ := stamp.live active
  have off : (site ip layout).offset < 64 := (Venue.Tick.splitTick ..).1
  exact ⟨BankReleaseMark.real (ptr:=dataPtr acc) (raw:=raw) mark bytes page.width (by omega) (by omega) (by omega) off,
    ⟨ReleaseMember.location mark.data gen (by omega),TickRecord.widthLocation ..,rfl,
      mark.fields,by omega,by omega⟩,ptr,⟨lead,bound.fits⟩,space,⟨recordData,by omega⟩,size,bound.record⟩

theorem input (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip)
    (bank : Bank s w p len xs ctx (position p xs i) (record p len xs) l e ip rec layout prior)
    (run : Tick.before ctx (record p len xs) (position p xs i) l w = .ok () v)
    (good : Admitted ip rec layout)
    (post : Outcome s w v p xs ctx e ip rec layout prior)
    (f : Carry v z ctx (position p xs i)) (space : 408 ≤ z.stackSp.toNat) :
    Input s z p len xs ctx e ip rec layout := by
  have current := PlacementDepartureStamp.prepared bank run
  have stamp := PlacementDepartureCarry.stamped f current
  have lo := Nat.le_trans f.stack f.lo
  have hi := f.hi
  have high := bank.data.high
  have size := bank.data.recSize
  have pos := span h ready tail (selected chosen) (show ip.data.length = 157 from chosen.2.2.2.2.2.1)
  have im : BytesAt v (record p len xs) rec.data :=
    FundEvent.move bank.data.record (fun j ge _ => post.1.keep j (by omega))
  have bytes := PlacementDepartureCarry.before f im high (by rw [size];exact pos.record)
  refine ⟨space,lo,hi,high,bytes,size,stamp,?_⟩
  intro active
  have page := post.2
  rw [ite_eq_left active] at page
  obtain ⟨raw,acc,hit,ptr,im,_⟩ := PlacementDeparturePage.matched active good page
  have bound := span h ready tail hit.slot hit.width
  have data := PlacementDepartureCarry.page f im hit.width (apart h ready tail chosen hit)
  have address : z.readU64 (ctx+416) = v.readU64 (ctx+416) :=
    PlacementDepartureCarry.wordAt f 416 (by decide)
  exact ⟨raw,acc,hit,received stamp active lo hi space bytes size high hit bound data
    (address.trans ptr)⟩

end Program.PlacementDepartureInput
