import PlacementOutputFrame

namespace Program.PlacementOutputReadback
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

open PlacementDepartureResult (Result)
open PlacementDepartureSpan (table)
open Governance (asBytes)

open PlacementOutputLayout (page layout)
open PlacementOutputSaved (Saved image)
open PlacementPackedTrailer (ident)
open PlacementDestination (row)
open PlacementMemberDecision (kind)
open PlacementDeparturePage (Match)
variable {j : Ptr}

open PlacementOutputFrame (outsidePage)
open PlacementDepartureRemoval (Removal)
open PlacementDepartureInput (point)

def Indexed (s w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) (ip : Raw) :=
  let book := rows s p xs
  kind ip = 1 → ∃ raw acc d,
    let a := point ip book.layout raw acc
    Match s p xs e ip book.exec book.layout raw acc ∧
    Removal e (rest s p xs) ip book.exec book.layout raw d ∧
    BytesAt w a.p (Venue.Tick.writeCell a.raw a.loc d).data ∧
    DepartureReceipt.balanced a d ∧ DepartureReceipt.neighbors a d

def Booked (s w : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (i total : Ptr) (ip : Raw) :=
  w.readU64 (position p xs i+53+84) = total ∧
    (w.readU32 (position p xs i+53+92)).toNat = number (BankWire.message s p xs len) ip

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip) (first : Frame s v m)
    (start : Start s v z p len xs ctx i total e ip) (out : Result s z u t p len xs e ip)
    (saved : Saved s t w p len xs cost total)

include h ready tail first start out saved

theorem past (hi : 0x400000000 ≤ j.toNat)
    (afterPage : (page p len xs).toNat+6349 ≤ j.toNat) : w.mem j = u.mem j := by
  have a := start.sep
  have b := (layout h ready tail).beforePage
  have cap := (page p len xs).toNat_lt
  have eq : (record p len xs+81).toNat = (record p len xs).toNat+81 :=
    u64_add_ofNat_toNat_noWrap (k:=81) (by omega)
  exact (outsidePage h ready tail first start out saved hi (by unfold inSpanNat;omega)).trans
    ((out.record.frame j (by unfold inSpanNat;omega)).trans
      (out.counters.frame j (.inr (by omega)) (.inr (by omega))))

theorem indexed : Indexed s w p xs e ip := by
  intro live
  obtain ⟨raw,acc,d,hit,remove,post⟩ := out.event.page live
  have bounds := span h ready tail hit.slot hit.width
  refine ⟨raw,acc,d,hit,remove,?_,post.delta,post.siblings⟩
  exact FundEvent.move post.data fun j ge _ =>
    past h ready tail first start out saved (Nat.le_trans bounds.high ge) (Nat.le_trans bounds.order ge)

include chosen

theorem booked : Booked s w p len xs i total ip := by
  have bounds := span h ready tail (selected chosen) (n:=157) chosen.2.2.2.2.2.1
  have bound : (position p xs i).toNat+157 < 2^64 := bounds.fits
  have high : 0x400000000 ≤ (position p xs i).toNat := bounds.high
  have left : (page p len xs).toNat+6349 ≤ (position p xs i).toNat := bounds.order
  have eq (j : Ptr) (lo : (position p xs i).toNat ≤ j.toNat) : w.mem j = t.mem j :=
    outsidePage h ready tail first start out saved (by omega) (by unfold inSpanNat;omega)
  let a := position p xs i+53
  have shift : a.toNat = (position p xs i).toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  have c : (a+84).toNat = a.toNat+84 := u64_add_ofNat_toNat_noWrap (k:=84) (by omega)
  have b : (a+92).toNat = a.toNat+92 := u64_add_ofNat_toNat_noWrap (k:=92) (by omega)
  have am : w.readU64 (a+84) = t.readU64 (a+84) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => eq j (by omega))
  have ct : w.readU32 (a+92) = t.readU32 (a+92) :=
    MemBytes.readU32_of_mem_eq (by omega) (fun j ge _ => eq j (by omega))
  have old := PlacementDepartureResult.reservation h ready tail chosen start out
  exact ⟨am.trans old.1,(congrArg UInt32.toNat ct).trans old.2⟩

end Program.PlacementOutputReadback
