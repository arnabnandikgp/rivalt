import PlacementDepartureRemoval

namespace Program.PlacementDepartureMovement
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

open PlacementDepartureInput (Input record point location)

open PlacementDepartureRemoval (AllowedMove Removal)

def log (ip rec layout : Raw) (next : Ptr) :=
  if kind ip = 1 then DepartureEvent.event rec.data
    (Venue.Release.memberLog (location ip rec layout) (origin ip)) next.toNat
  else PlaceMovement.event rec.data next.toNat

def depth (ip : Raw) := if kind ip = 1 then 408 else 112

structure Moved (s z u : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (ip rec layout : Raw) (next : Ptr) : Prop where
  level : u.stackSp.toNat + depth ip = z.stackSp.toNat
  trace : traceOf u = traceOf (OwnerTriple.logged z [log ip rec layout next])
  keep : ∀ j : Ptr, z.stackSp.toNat ≤ j.toNat →
    (kind ip = 1 → ∀ raw acc, Match s p xs e ip rec layout raw acc →
      ¬ inSpanNat (dataPtr acc) 4393 j) → u.mem j = z.mem j
  page : kind ip = 1 → ∃ raw acc d, Match s p xs e ip rec layout raw acc ∧
    Removal e (rest s p xs) ip rec layout raw d ∧
    DepartureReceipt.Post z u (point ip layout raw acc) d (log ip rec layout next)

theorem moved (bank : Input s z p len xs ctx e ip rec layout)
    (good : Admitted ip rec layout)
    (step : PlacementDeparture.movement ctx (record p len xs) next z = .ok () u) :
    Moved s z u p xs e ip rec layout next := by
  by_cases live : kind ip = 1
  · obtain ⟨raw,acc,hit,source⟩ := bank.live live
    obtain ⟨d,yes,post⟩ := DepartureReceipt.receipt source step
    have event : log ip rec layout next =
        DepartureRoute.event rec.data (location ip rec layout) (point ip layout raw acc) next := by
      rw [log,ite_eq_left live];rfl
    have lay := TickCounter.layout source.old.data source.old.size source.old.off
    rw [← event] at post
    exact ⟨by rw [depth,ite_eq_left live];exact PlacementDepartureLevel.movement source step,
      post.trace,fun j ge avoid => post.keep j ge
        (TickHandoff.outsidePage lay (avoid live raw acc hit)),
      fun _ => ⟨raw,acc,d,hit,(PlacementDepartureRemoval.allowed bank good live hit).mp yes,post⟩⟩
  · obtain ⟨t,op,level,emits⟩ := PlacementDepartureRemoval.idle bank live next
    rw [op] at step
    cases step
    exact ⟨by rw [depth,ite_eq_right live];exact level,by rw [log,ite_eq_right live];exact emits.trace,
      fun j ge _ => emits.keep j ge,fun yes => (live yes).elim⟩

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (post : Moved s z u p xs e ip rec layout next)
include h ready tail post

theorem same (j : Ptr) (lo : z.stackSp.toNat ≤ j.toNat) (hi : j.toNat < 0x400000000) :
    u.mem j = z.mem j := by
  apply post.keep j lo
  intro _ raw acc page
  have low := (span h ready tail page.slot page.width).high
  unfold inSpanNat
  omega

theorem coverage (bank : Input s z p len xs ctx e ip rec layout) :
    full u ctx = full z ctx := by
  have hi := bank.limit
  have low := bank.low
  have step (j : Nat) (bound : j ≤ 32) :
      u.readU64 (ctx+UInt64.ofNat j) = z.readU64 (ctx+UInt64.ofNat j) := by
    have pos : (ctx+UInt64.ofNat j).toNat = ctx.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega)
      (fun k ge lt => same h ready tail post k (by omega) (by omega))
  have len : u.readU64 (ctx+24) = z.readU64 (ctx+24) := step 24 (by decide)
  have bits : u.readU64 (ctx+32) = z.readU64 (ctx+32) := step 32 (by decide)
  rw [full,full,len,bits]

theorem positionBytes (chosen : Chosen s p xs e i ip) (j : Ptr) (lo : z.stackSp.toNat ≤ j.toNat)
    (ge : (position p xs i).toNat ≤ j.toNat) (lt : j.toNat < (position p xs i).toNat+157) :
    u.mem j = z.mem j := by
  apply post.keep j lo
  intro _ raw acc page
  have sep := apart h ready tail chosen page
  unfold inSpanNat
  omega

end Program.PlacementDepartureMovement
