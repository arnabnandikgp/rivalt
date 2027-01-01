import PlacementOutputCounters

namespace Program.PlacementOutputResult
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

open PlacementOutputBranch (Checks)
open PlacementOutputEntry (Context Accept Refused)
open PlacementOutputFrame (events Outside)
open PlacementOutputReadback (Booked Indexed)
open PlacementOutputCounters (Counters)
open PlacementPostingPrice (Price Amounts)
variable {mask : Ptr} {rt : StartRule.Runtime}

/-- The final bank projection mentions only the starting and ending states.
Neither the movement state nor the counter stores are supplied as assumptions. -/
structure Output (s w : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (ip : Raw) (mask i retained cost total : Ptr) : Prop where
  checks : Checks s p len xs e mask i ip retained
  price : Price (BankWire.message s p xs len) (rows s p xs).risk ip retained cost total
  funds : Amounts (BankWire.message s p xs len) ip retained cost total
  booked : Booked s w p len xs i total ip
  counters : Counters s w p len xs ip
  tick : Indexed s w p xs e ip
  bits : ∃ n : UInt16, BytesAt w (page p len xs+107) (encode 2 n.toNat) ∧
    ∀ k, k < 16 → n.toNat.testBit k =
      if (ident (BankWire.message s p xs len)).toNat % 16 = k then true
      else (Wire.read (rows s p xs).order.data 107 2).testBit k
  bytes : BytesAt w (row (page p len xs) (ident (BankWire.message s p xs len)))
    (image (BankWire.message s p xs len) (rows s p xs) cost)
  trace : traceOf w = traceOf (OwnerTriple.logged s
    (events (BankWire.message s p xs len) (rows s p xs) ip cost total))
  kept : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → Outside s p len xs e ip i j → w.mem j = s.mem j

def Committed (s w : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) :=
  ∃ ip mask i retained cost total, Output s w p len xs e ip mask i retained cost total

variable (c : Context s p len height xs e rt keys)
include c

theorem committed (ok : PlacementEntry.run p height s = .ok () w) :
    Accept s p len height xs e ∧ Committed s w p len xs e := by
  obtain ⟨yes,_,_,_,mask,i,ip,retained,_,_,_,_,_,_,checks,_,_,_,done⟩ :=
    PlacementOutputEntry.accepted c ok
  obtain ⟨_,_,_,cost,total,_,_,_,_,_,first,_,price,amounts,start,_,out,saved⟩ := done
  have ready := yes.1
  have tail := c.tail ready
  exact ⟨yes,ip,mask,i,retained,cost,total,checks,price,amounts,
    PlacementOutputReadback.booked c.h ready tail checks.2.1 first start out saved,
    PlacementOutputCounters.writes c.h ready tail first start out saved,
    PlacementOutputReadback.indexed c.h ready tail first start out saved,
    saved.mask,saved.bytes,PlacementOutputFrame.trace first start out saved,
    fun _ => PlacementOutputFrame.kept first start out saved⟩

theorem outcome :
    (Accept s p len height xs e ∧ ∃ w, PlacementEntry.run p height s = .ok () w ∧
      Committed s w p len xs e) ∨
    (¬ Accept s p len height xs e ∧ Refused s p height) := by
  by_cases yes : Accept s p len height xs e
  · obtain ⟨w,ok⟩ := (PlacementOutputEntry.decision c).mpr yes
    exact .inl ⟨yes,w,ok,(committed c ok).2⟩
  · exact .inr ⟨yes,(PlacementOutputEntry.rollback c).mpr yes⟩

end Program.PlacementOutputResult
