import PlacementOutputLayout

namespace Program.PlacementOutputWindow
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

open PlacementOutputLayout (page ownerKey actorKey Layout)
variable {j : Ptr} {data : Bytes}

def Protected (p len : Ptr) (xs : List SerializedAccSpec) (j : Ptr) :=
  0x400000000 ≤ j.toNat ∧
  (j.toNat < (margin p len xs).toNat+101 ∨ (margin p len xs).toNat+109 ≤ j.toNat) ∧
  (j.toNat < (record p len xs).toNat+81 ∨ (record p len xs).toNat+124 ≤ j.toNat) ∧
  (j.toNat < (page p len xs).toNat+6349 ∨ (OwnerPair.message p xs).toNat ≤ j.toNat)

def Stable (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  ∀ j : Ptr, Protected p len xs j → t.mem j = s.mem j

theorem stable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip) (first : Frame s v m)
    (start : Start s v z p len xs ctx i total e ip) (out : Result s z u t p len xs e ip) :
    Stable s t p len xs := by
  intro j protect
  obtain ⟨high,ma,rec,other⟩ := protect
  have lo : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  have frame := first.level
  have desc := start.frame.stack
  have eq : (record p len xs+81).toNat = (record p len xs).toNat+81 :=
    u64_add_ofNat_toNat_noWrap (k:=81) (by have := start.data.data.fits;have := start.data.size;omega)
  refine (out.record.frame j (by unfold inSpanNat;omega)).trans
    ((out.counters.frame j ma (by omega)).trans
      ((out.event.keep j (by omega) ?_).trans
        ((start.frame.keep j (by omega) ?_).trans (first.keep j (by omega)))))
  · intro _ raw acc hit
    have shape := span h ready tail hit.slot hit.width
    have left : (page p len xs).toNat+6349 ≤ (dataPtr acc).toNat := shape.order
    have right := shape.message
    unfold inSpanNat
    omega
  · have shape := span h ready tail (selected chosen) (n:=157) chosen.2.2.2.2.2.1
    have left : (page p len xs).toNat+6349 ≤ (position p xs i).toNat := shape.order
    have right : (position p xs i).toNat+157 ≤ (OwnerPair.message p xs).toNat := shape.message
    omega

variable (lay : Layout p len xs) (same : Stable s t p len xs)
include lay same

theorem early {a : Ptr} (im : BytesAt s a data)
    (high : 0x400000000 ≤ a.toNat) (before : a.toNat+data.length ≤ (margin p len xs).toNat) :
    BytesAt t a data := by
  have a := lay.beforeRecord
  have b := lay.beforePage
  exact FundEvent.move im (fun j ge lt => same j ⟨by omega,.inl (by omega),.inl (by omega),.inl (by omega)⟩)

theorem financial (im : BytesAt s (record p len xs+10) data) (lenKey : data.length = 32) :
    BytesAt t (record p len xs+10) data := by
  have a := lay.beforeRecord
  have b := lay.beforePage
  have c := lay.actor
  have d := lay.actorEnd
  have pos := PlacementOutputLayout.recordOffset lay
  exact FundEvent.move im (fun j ge lt => same j ⟨by omega,.inr (by omega),.inl (by omega),.inl (by omega)⟩)

theorem destination (im : BytesAt s (page p len xs) data) (size : data.length = 6349) :
    BytesAt t (page p len xs) data := by
  have a := lay.beforeRecord
  have b := lay.beforePage
  have c := lay.actor
  have d := lay.actorEnd
  exact FundEvent.move im (fun j ge lt => same j ⟨by omega,.inr (by omega),.inr (by omega),.inl (by omega)⟩)

theorem message (im : BytesAt s (OwnerPair.message p xs) data) :
    BytesAt t (OwnerPair.message p xs) data := by
  have a := lay.beforeRecord
  have b := lay.beforePage
  have c := lay.actor
  have d := lay.actorEnd
  have last := lay.msg
  exact FundEvent.move im (fun j ge _ => same j ⟨by omega,.inr (by omega),.inr (by omega),.inr ge⟩)

end Program.PlacementOutputWindow
