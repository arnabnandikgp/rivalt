import PlacementOutputEntry

namespace Program.PlacementOutputFrame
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

def events (msg : Bytes) (book : PlacementBank.Rows) (ip : Raw) (cost total : Ptr) :=
  [PlacementDepartureMovement.log ip book.exec book.layout (word book.exec 108+1),
   RestingPayload.payload (image msg book cost) (201+PlaceShape.rows msg*44) total]

def Outside (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (ip : Raw) (i j : Ptr) :=
  let book := rows s p xs
  let id := ident (BankWire.message s p xs len)
  (j.toNat < (margin p len xs).toNat+101 ∨ (margin p len xs).toNat+109 ≤ j.toNat) ∧
  (j.toNat < (record p len xs).toNat+81 ∨ (record p len xs).toNat+124 ≤ j.toNat) ∧
  ¬inSpanNat (page p len xs+107) 2 j ∧ ¬inSpanNat (row (page p len xs) id) 390 j ∧
  (j.toNat < (position p xs i).toNat+137 ∨ (position p xs i).toNat+149 ≤ j.toNat) ∧
  (kind ip = 1 → ∀ raw acc, Match s p xs e ip book.exec book.layout raw acc →
    ¬inSpanNat (dataPtr acc) 4393 j)

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip) (first : Frame s v m)
    (start : Start s v z p len xs ctx i total e ip) (out : Result s z u t p len xs e ip)
    (saved : Saved s t w p len xs cost total)

include first start out saved

theorem trace :
    traceOf w = traceOf (OwnerTriple.logged s
      (events (BankWire.message s p xs len) (rows s p xs) ip cost total)) := by
  rw [saved.trace,OwnerEmit.loggedTrace _ (PlacementDepartureResult.trace out),
    OwnerEmit.loggedTrace _ (OwnerEmit.loggedTrace _ (start.frame.quiet.trans first.trace))]
  simp only [OwnerTriple.logged,List.append_assoc,events,List.map_cons,List.map_nil,
    List.cons_append,List.nil_append]

omit saved in
theorem level : t.stackSp.toNat ≤ s.stackSp.toNat := by
  have one := first.level
  have two := start.frame.stack
  have three := PlacementDepartureResult.level out
  omega

theorem kept (hi : s.stackSp.toNat ≤ j.toNat)
    (free : Outside s p len xs e ip i j) : w.mem j = s.mem j := by
  obtain ⟨ma,rec,mask,slot,pos,tick⟩ := free
  have bound := level first start out
  have upper := first.level
  have lower := start.frame.stack
  have eq : (record p len xs+81).toNat = (record p len xs).toNat+81 :=
    u64_add_ofNat_toNat_noWrap (k:=81) (by have := start.data.data.fits;have := start.data.size;omega)
  exact (saved.kept j (by omega) mask slot).trans
    ((out.record.frame j (by unfold inSpanNat;omega)).trans
      ((out.counters.frame j ma (by omega)).trans
        ((out.event.keep j (by omega) tick).trans
          ((start.frame.keep j (by omega) pos).trans (first.keep j hi)))))

include h ready tail

theorem outsidePage (hi : 0x400000000 ≤ j.toNat) (off : ¬inSpanNat (page p len xs) 6349 j) :
    w.mem j = t.mem j := by
  have base : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  have low := level first start out
  have cap := (layout h ready tail).msg
  have endAt := (OwnerPair.message p xs).toNat_lt
  have eq : (page p len xs+107).toNat = (page p len xs).toNat+107 :=
    u64_add_ofNat_toNat_noWrap (k:=107) (by omega)
  have bd := PlacementDestination.bounded (ident (BankWire.message s p xs len))
  have rowEq := PlacementDestination.rowNat (p:=page p len xs) (by omega)
    (ident (BankWire.message s p xs len))
  unfold inSpanNat at off
  exact saved.kept j (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)

end Program.PlacementOutputFrame
