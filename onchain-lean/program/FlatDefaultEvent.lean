import FlatDefaultEventEnd

namespace Program.FlatDefaultEvent
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FundBuffer (Prefix Source headerBytes)
open EventBuffer (descriptor)
open Governance (field asBytes)
open AdlPermitRule (address)
open CollectSequence (bind)
open SweepFeesBuffer (constant octet)

open FlatDefaultData (Data Width)
open FlatDefaultRows (Rows changed)
open FlatDefaultSpace (Space)
open FlatDefaultRead (Journal)
open FlatDefaultFunds (Balances)

open FlatDefaultEventInput (Sources)
open FlatDefaultDebt (low high)
open FlatDefaultReserve (atom returned)
open FlatDefaultBudget (nfit rfit)

open FlatDefaultEventStart (start)
open FlatDefaultEventEnd (amounts last)
open WideValue (join)

abbrev emit (q : Slots) (b : Bundle) :=
  FlatDefaultOffer.emit q (atom b) (returned b) (low b) (high b)

theorem parts (q : Slots) (b : Bundle) :
    emit q b = (do
      let p ← start q
      amounts q b p
      last q p
      sysLogData p 1 : SolanaM Unit) := by
  simp only [emit,FlatDefaultOffer.emit,FlatDefault.event,FlatDefault.eventStart,start,
    FundBuffer.header,Owner.seed,UInt64.zero_add,amounts,last,GovernRole.assoc,CreateInvoke.pureBind]

theorem logged (src : Sources s q b) (w : Width b) (acc : accounting b)
    (enc : join (low b) (high b) = face b) (room : 296 ≤ s.stackSp.toNat) :
    ∃ t, emit q b s = .ok () t ∧ GovernEmit.Emits s t (event b) := by
  obtain ⟨_,a,h⟩ := FlatDefaultEventStart.written src w room
  obtain ⟨_,c,k⟩ := FlatDefaultEventEnd.body src acc enc h
  obtain ⟨u,d,out⟩ := FlatDefaultEventEnd.tail src k
  have size : (event b).length = 277 := by
    have len := out.length
    simp only [descriptor,List.length_append,width] at len
    omega
  have done := EventBuffer.finishAt 277 (by decide) out.frame size
  exact ⟨_,by rw [parts,bind a,bind c,bind d];exact done,
    OwnerEmit.loggedTrace _ out.frame.trace,out.frame.keeps⟩

end Program.FlatDefaultEvent
