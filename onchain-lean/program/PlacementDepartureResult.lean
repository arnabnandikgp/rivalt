import PlacementDepartureClear

namespace Program.PlacementDepartureResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankTail (Tail rest)
open PlacementBankInput (rows slots)
open PlacementBankStep (Ready)
open AccountView (dataPtr keyPtr)
open CollectSequence (bind refused)
open PlacementChosen (Chosen cursor)
open PlacementTickPass (position)
open PlacementDepartureSpan (span selected apart)
open PlacementSiteGate (Admissible Prepared)
open PlacementRequestTerms (Valid)
open PlacementPostingSlot (number)
open PlacementDepartureInput (record)
open PlacementDepartureStart (Start margin)
open PlacementDepartureSteps (depart movement afterCounters)
open PlacementDepartureGate (AllowedExit EventStep)
open PlacementDepartureClear (clear counters)
variable {s t u v w y z : SvmState} {p len ctx i height total cost retained : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {ip : Raw} {k : Key} {b : UInt8} {m n : Nat}

structure Result (s z u t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (ip : Raw) : Prop where
  allowed : AllowedExit s p len xs e ip
  event : EventStep s z u p xs e ip
  counters : counters u p len xs (rows s p xs)
  record : clear s u t p len xs ip

theorem level (out : Result s z u t p len xs e ip) :
    t.stackSp.toNat + PlacementDepartureMovement.depth ip = z.stackSp.toNat := by
  rw [out.record.level]
  exact out.event.level

theorem trace (out : Result s z u t p len xs e ip) :
    let book := rows s p xs
    traceOf t = traceOf (OwnerTriple.logged z
      [PlacementDepartureMovement.log ip book.exec book.layout (word book.exec 108+1)]) :=
  out.record.write.quiet.trans (out.counters.quiet.trans out.event.trace)

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip) (start : Start s v z p len xs ctx i total e ip)
include h ready tail chosen start

theorem receipt (run : depart p len xs ctx i z = .ok () t) :
    ∃ u, Result s z u t p len xs e ip := by
  obtain ⟨yes,u,_,event,done⟩ := (PlacementDepartureGate.accepted h ready tail start).mp run
  have sep := start.sep
  have bound := start.data.data.fits
  have width := start.data.size
  have writes : counters u p len xs (rows s p xs) :=
    PlaceAdvance.exactWrites yes.2.2 (by omega) (by omega)
  exact ⟨u,yes,event,writes,PlacementDepartureClear.cleared h ready tail chosen start event writes done⟩

theorem positionBytes (out : Result s z u t p len xs e ip) (j : Ptr)
    (lo : (position p xs i).toNat ≤ j.toNat)
    (hi : j.toNat < (position p xs i).toNat+157) : t.mem j = z.mem j := by
  have last := PlacementDepartureClear.kept h ready tail chosen start out.event out.counters j lo hi
  have eq : (record p len xs+81).toNat = (record p len xs).toNat+81 :=
    u64_add_ofNat_toNat_noWrap (k:=81) (by have := start.data.data.fits;have := start.data.size;omega)
  have bound : (record p len xs).toNat+124 ≤ (position p xs i).toNat :=
    (span h ready tail (selected chosen) (n:=157) chosen.2.2.2.2.2.1).record
  exact (out.record.frame j (by unfold inSpanNat;omega)).trans last

theorem reservation (out : Result s z u t p len xs e ip) :
    t.readU64 (position p xs i+53+84) = total ∧
    (t.readU32 (position p xs i+53+92)).toNat = number (BankWire.message s p xs len) ip := by
  have bound : (position p xs i).toNat+157 < 2^64 :=
    (span h ready tail (selected chosen) (n:=157) chosen.2.2.2.2.2.1).fits
  let a := position p xs i+53
  have shift : a.toNat = (position p xs i).toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  have c : (a+84).toNat = a.toNat+84 := u64_add_ofNat_toNat_noWrap (k:=84) (by omega)
  have b : (a+92).toNat = a.toNat+92 := u64_add_ofNat_toNat_noWrap (k:=92) (by omega)
  have eq : t.readU64 (a+84) = z.readU64 (a+84) :=
    MemBytes.readU64_of_mem_eq (by omega)
      (fun j ge lt => positionBytes h ready tail chosen start out j (by omega) (by omega))
  have same : t.readU32 (a+92) = z.readU32 (a+92) :=
    MemBytes.readU32_of_mem_eq (by omega)
      (fun j ge lt => positionBytes h ready tail chosen start out j (by omega) (by omega))
  exact ⟨eq.trans start.amount,(congrArg UInt32.toNat same).trans start.count⟩

end Program.PlacementDepartureResult
