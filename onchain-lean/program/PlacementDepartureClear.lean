import PlacementDepartureGate

namespace Program.PlacementDepartureClear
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

open PlacementDepartureGate (AllowedExit EventStep close allUsed)

def flag (msg : Bytes) (ip : Raw) : UInt8 := if number msg ip = 0 then 0 else 2

def counters (u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (book : PlacementBank.Rows) :=
  Changed u (afterCounters u p len xs book) (margin p len xs) (record p len xs)
    (word book.exec 108) (word book.ma 101) (word book.exec 116)

def clear (s u t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (ip : Raw) :=
  Chunk (afterCounters u p len xs (rows s p xs)) t (record p len xs+81) 27
    (flag (BankWire.message s p xs len) ip :: List.replicate 26 0)

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip) (start : Start s v z p len xs ctx i total e ip)
    (post : EventStep s z u p xs e ip) (writes : counters u p len xs (rows s p xs))
include h ready tail chosen start post writes

theorem kept (j : Ptr) (lo : (position p xs i).toNat ≤ j.toNat)
    (hi : j.toNat < (position p xs i).toNat+157) :
    (afterCounters u p len xs (rows s p xs)).mem j = z.mem j := by
  have sz : ip.data.length = 157 := chosen.2.2.2.2.2.1
  have bound := span h ready tail (selected chosen) sz
  have sep : (record p len xs).toNat+124 ≤ (position p xs i).toNat := bound.record
  have before := start.sep
  have first := start.data.low
  have cap := start.data.limit
  have pos := start.frame.above
  exact (writes.frame j (by omega) (by omega)).trans
    (PlacementDepartureMovement.positionBytes h ready tail post chosen j (by omega) lo hi)

theorem count :
    let a := position p xs i+53
    let y := afterCounters u p len xs (rows s p xs)
    y.readU64 (a+84) = total ∧
    (y.readU32 (a+92)).toNat = number (BankWire.message s p xs len) ip ∧
    PlacementRecord.flag y a = flag (BankWire.message s p xs len) ip := by
  have bound : (position p xs i).toNat+157 < 2^64 :=
    (span h ready tail (selected chosen) (n:=157) chosen.2.2.2.2.2.1).fits
  let a := position p xs i+53
  let y := afterCounters u p len xs (rows s p xs)
  have shift : a.toNat = (position p xs i).toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  have c : (a+84).toNat = a.toNat+84 := u64_add_ofNat_toNat_noWrap (k:=84) (by omega)
  have b : (a+92).toNat = a.toNat+92 := u64_add_ofNat_toNat_noWrap (k:=92) (by omega)
  have eq : y.readU64 (a+84) = z.readU64 (a+84) :=
    MemBytes.readU64_of_mem_eq (by omega)
      (fun j ge lt => kept h ready tail chosen start post writes j (by omega) (by omega))
  have same : y.readU32 (a+92) = z.readU32 (a+92) :=
    MemBytes.readU32_of_mem_eq (by omega)
      (fun j ge lt => kept h ready tail chosen start post writes j (by omega) (by omega))
  have num : (y.readU32 (a+92)).toNat = number (BankWire.message s p xs len) ip :=
    (congrArg UInt32.toNat same).trans start.count
  refine ⟨eq.trans start.amount,num,?_⟩
  change PlacementRecord.flag y a = _
  simp only [PlacementRecord.flag,flag,beq_iff_eq,← UInt32.toNat_inj,UInt32.toNat_zero,num]

theorem cleared (done : close p len xs i (rows s p xs) u = .ok () t) :
    clear s u t p len xs ip := by
  have fit := start.data.data.fits
  have size := start.data.size
  obtain ⟨x,op,chunk⟩ := PlacementRecord.result (s:=afterCounters u p len xs (rows s p xs))
    (p:=position p xs i+53) (r:=record p len xs) (by omega)
  rw [close,op] at done
  cases done
  rw [(count h ready tail chosen start post writes).2.2] at chunk
  exact chunk

end Program.PlacementDepartureClear
