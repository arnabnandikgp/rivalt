import PlacementDepartureSteps

namespace Program.PlacementDepartureGate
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

open PlacementDepartureMovement (Moved)
open PlacementSiteGate (Admissible Prepared)
open PlacementContextData (Inputs)
open PlacementRequestRoute (prepare)
open PlacementContext (base)
variable {y bfr : SvmState} {b : UInt8}

open PlacementDepartureStart (Start margin covered)
open PlaceAdvance (Room Changed)
variable {book : PlacementBank.Rows}

open PlacementDepartureSteps (increase afterCounters depart movement advance decidableIncrease)
open PlacementDepartureMovement (moved coverage)
open PlacementDepartureRemoval (decision)
open FundChunk (Chunk)

def allUsed (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (ip : Raw) :=
  let book := rows s p xs
  covered e (BankWire.message s p xs len) book.ma ip book.exec book.layout (rest s p xs)

def AllowedExit (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (ip : Raw) :=
  let book := rows s p xs
  AllowedMove e (rest s p xs) ip book.exec book.layout ∧
    allUsed s p len xs e ip = true ∧ increase book

def EventStep (s z u : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (ip : Raw) :=
  let book := rows s p xs
  Moved s z u p xs e ip book.exec book.layout (word book.exec 108+1)

def close (p len : Ptr) (xs : List SerializedAccSpec) (i : Ptr) (book : PlacementBank.Rows)
    (u : SvmState) :=
  PlacementPosting.record (record p len xs) (position p xs i+53) (afterCounters u p len xs book)

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (start : Start s v z p len xs ctx i total e ip)
include h ready tail start

theorem following (room : (word (rows s p xs).exec 108).toNat+1 < 2^64)
    (op : movement p len xs ctx (rows s p xs) z = .ok () u) :
    EventStep s z u p xs e ip ∧
    depart p len xs ctx i z =
      if allUsed s p len xs e ip then
        if @decide (increase (rows s p xs)) (decidableIncrease (rows s p xs))
          then close p len xs i (rows s p xs) u
        else .err 6010 u
      else .err 6028 u := by
  have post := moved start.data start.good op
  refine ⟨post,?_⟩
  rw [PlacementDepartureSteps.steps start,ite_eq_left room,bind op,
    PlacementDepartureSteps.counters,coverage h ready tail post start.data,start.coverage]
  rfl

theorem accepted :
    depart p len xs ctx i z = .ok () t ↔
      AllowedExit s p len xs e ip ∧
      ∃ u, movement p len xs ctx (rows s p xs) z = .ok () u ∧
        EventStep s z u p xs e ip ∧ close p len xs i (rows s p xs) u = .ok () t := by
  constructor
  · intro run
    have same := run
    rw [PlacementDepartureSteps.steps start] at run
    split at run
    · next fresh =>
      rw [bind_ok_iff,OwnerContext.one] at run
      obtain ⟨u,op,_⟩ := run
      obtain ⟨post,after⟩ := following h ready tail start fresh op
      rw [after] at same
      split at same
      · next covered =>
        split at same
        · next fits =>
          letI := decidableIncrease (rows s p xs)
          exact ⟨⟨(decision start.data start.good _).mp ⟨u,op⟩,covered,of_decide_eq_true fits⟩,
            u,op,post,same⟩
        · cases same
      · cases same
    · cases run
  · rintro ⟨⟨_,covered,room⟩,u,op,_,done⟩
    letI := decidableIncrease (rows s p xs)
    rw [(following h ready tail start room.1 op).2,covered,decide_eq_true room]
    exact done

theorem guard :
    (∃ t, depart p len xs ctx i z = .ok () t) ↔ AllowedExit s p len xs e ip := by
  constructor
  · rintro ⟨t,run⟩
    exact ((accepted h ready tail start).mp run).1
  · intro pass
    obtain ⟨u,op⟩ := (decision start.data start.good (word (rows s p xs).exec 108+1)).mpr pass.1
    have after := (following h ready tail start pass.2.2.1 op).1
    have size := start.data.size
    have fit := start.data.data.fits
    obtain ⟨t,stored,_⟩ := PlacementRecord.result (s:=afterCounters u p len xs (rows s p xs))
      (p:=position p xs i+53) (r:=record p len xs) (by omega)
    exact ⟨t,(accepted h ready tail start).mpr ⟨pass,u,op,after,stored⟩⟩

end Program.PlacementDepartureGate
