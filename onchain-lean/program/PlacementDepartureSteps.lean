import PlacementDepartureStart
import PlaceAdvance
import PlacementRecord

namespace Program.PlacementDepartureSteps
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

def increase (book : PlacementBank.Rows) :=
  Room (word book.exec 108) (word book.ma 101) (word book.exec 116)

def afterCounters (u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (book : PlacementBank.Rows) :=
  PlaceAdvance.written u (margin p len xs) (record p len xs)
    (word book.exec 108) (word book.ma 101) (word book.exec 116)

def depart (p len : Ptr) (xs : List SerializedAccSpec) (ctx i : Ptr) :=
  PlacementDeparture.finish ctx (margin p len xs) (record p len xs) (position p xs i+53)

def movement (p len : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr) (book : PlacementBank.Rows) :=
  PlacementDeparture.movement ctx (record p len xs) (word book.exec 108+1)

def advance (p len : Ptr) (xs : List SerializedAccSpec) (ctx i : Ptr) (book : PlacementBank.Rows) :
    SolanaM Unit := do
  PlaceExit.counters (margin p len xs) (record p len xs)
    (word book.exec 108) (word book.ma 101) (word book.exec 116)
    (PlacementExtras.complete (← loadU64 ctx 24) (← loadU64 ctx 32))
  PlacementPosting.record (record p len xs) (position p xs i+53)

def decidableIncrease (book : PlacementBank.Rows) : Decidable (increase book) := by
  unfold increase Room
  infer_instance

theorem counters (p len : Ptr) (xs : List SerializedAccSpec) (ctx i : Ptr)
    (book : PlacementBank.Rows) (u : SvmState) :
    advance p len xs ctx i book u = if full u ctx then
      if @decide (increase book) (decidableIncrease book) then
        PlacementPosting.record (record p len xs) (position p xs i+53) (afterCounters u p len xs book)
      else .err 6010 u
    else .err 6028 u := by
  letI := decidableIncrease book
  rw [advance,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..)]
  unfold full
  split
  · next used =>
    rw [used]
    split
    · next paid =>
      rw [bind (PlaceAdvance.advance (of_decide_eq_true paid : increase book))]
      rfl
    · next blocked =>
      rw [refused (PlaceAdvance.exhausted (mt decide_eq_true blocked : ¬increase book))]
  · next missing =>
    rw [Bool.eq_false_iff.mpr missing,refused PlaceAdvance.extra]

variable (start : Start s v z p len xs ctx i total e ip)
include start

theorem steps :
    let book := rows s p xs
    depart p len xs ctx i z =
      if (word book.exec 108).toNat+1 < 2^64 then
        (movement p len xs ctx book >>= fun _ => advance p len xs ctx i book) z
      else .err 6010 z := by
  have width := start.width
  have size := start.data.size
  have seq : loadU64 (record p len xs) 108 z = .ok (word (rows s p xs).exec 108) z := by
    rw [RouteRule.wordLoad]
    exact congrArg (fun n => SvmStep.ok n z) (OwnerRead.wordAt start.data.data 108 (by omega))
  have parent : loadU64 (margin p len xs) 101 z = .ok (word (rows s p xs).ma 101) z := by
    rw [RouteRule.wordLoad]
    exact congrArg (fun n => SvmStep.ok n z) (OwnerRead.wordAt start.ma 101 (by omega))
  have nonce : loadU64 (record p len xs) 116 z = .ok (word (rows s p xs).exec 116) z := by
    rw [RouteRule.wordLoad]
    exact congrArg (fun n => SvmStep.ok n z) (OwnerRead.wordAt start.data.data 116 (by omega))
  dsimp only
  rw [depart,PlacementDeparture.finish,bind seq,bind parent,bind nonce]
  split
  · next ok => rw [(PlaceAdvance.can _).mpr ok];rfl
  · next no => rw [Bool.eq_false_iff.mpr (mt (PlaceAdvance.can _).mp no)];rfl

end Program.PlacementDepartureSteps
