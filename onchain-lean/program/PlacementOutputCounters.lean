import PlacementOutputReadback

namespace Program.PlacementOutputCounters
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
open PlacementDepartureClear (flag)

structure Counters (s w : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (ip : Raw) : Prop where
  parent : (w.readU64 (margin p len xs+101)).toNat = (word (rows s p xs).ma 101).toNat+1
  execution : (w.readU64 (record p len xs+108)).toNat = (word (rows s p xs).exec 108).toNat+1
  nonce : (w.readU64 (record p len xs+116)).toNat = (word (rows s p xs).exec 116).toNat+1
  reset : BytesAt w (record p len xs+81) (flag (BankWire.message s p xs len) ip :: List.replicate 26 0)

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip) (first : Frame s v m)
    (start : Start s v z p len xs ctx i total e ip) (out : Result s z u t p len xs e ip)
    (saved : Saved s t w p len xs cost total)

include h ready tail first start out saved

theorem writes : Counters s w p len xs ip := by
  have hi := start.high
  have mid := start.sep
  have last := (layout h ready tail).beforePage
  have cap := (page p len xs).toNat_lt
  have addr : (record p len xs+81).toNat = (record p len xs).toNat+81 :=
    u64_add_ofNat_toNat_noWrap (k:=81) (by omega)
  have parent : (margin p len xs+101).toNat = (margin p len xs).toNat+101 :=
    u64_add_ofNat_toNat_noWrap (k:=101) (by omega)
  have seq : (record p len xs+108).toNat = (record p len xs).toNat+108 :=
    u64_add_ofNat_toNat_noWrap (k:=108) (by omega)
  have nonce : (record p len xs+116).toNat = (record p len xs).toNat+116 :=
    u64_add_ofNat_toNat_noWrap (k:=116) (by omega)
  have same (j : Ptr) (ge : 0x400000000 ≤ j.toNat) (lt : j.toNat < (page p len xs).toNat) :
      w.mem j = t.mem j :=
    outsidePage h ready tail first start out saved ge (by unfold inSpanNat;omega)
  have eq (j : Ptr) (ge : 0x400000000 ≤ j.toNat) (lt : j.toNat < (page p len xs).toNat)
      (off : j.toNat < (record p len xs).toNat+81 ∨ (record p len xs).toNat+108 ≤ j.toNat) :
      w.mem j = (afterCounters u p len xs (rows s p xs)).mem j :=
    (same j ge lt).trans (out.record.frame j (by unfold inSpanNat;omega))
  have wordEq (a : Ptr) (ge : 0x400000000 ≤ a.toNat) (lt : a.toNat+8 ≤ (page p len xs).toNat)
      (off : a.toNat+8 ≤ (record p len xs).toNat+81 ∨ (record p len xs).toNat+108 ≤ a.toNat) :
      w.readU64 a = (afterCounters u p len xs (rows s p xs)).readU64 a :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j lo top => eq j (by omega) (by omega) (by omega))
  constructor
  · rw [wordEq _ (by omega) (by omega) (by omega)]
    exact out.counters.margin
  · rw [wordEq _ (by omega) (by omega) (by omega)]
    exact out.counters.execution
  · rw [wordEq _ (by omega) (by omega) (by omega)]
    exact out.counters.order
  · apply FundEvent.move out.record.write.data
    intro j ge lt
    rw [out.record.len] at lt
    exact same j (by omega) (by omega)

end Program.PlacementOutputCounters
