import CancelRenewPosted
import BankCashImage

namespace Program.CancelRenewRows
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows)
open MakerClock (ptr stamp)
open CollectRows (Book)
open CollectTable (input)
open CancelIsolatedIndex (count rest Original)
open CancelEntryReached (Reached)
open BankTable (descriptor)
open PlacementContext (base Pointers)
variable {s t u v w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {i : Ptr} {m n : Nat} {corrected packed : Bool}

open CollectSequence (bind refused)
open CancelEntryAccount (Selected)
open CancelIsolatedIndex (cursor)
open CancelIsolatedBank (position load target)
open CancelWalkBank (Tail)
open CancelPriorSetup (staged setup)
open CancelClockLookup (depth)
open CollectView (View)
open CancelEntryIsolated (resume expired)
open CancelIsolatedPath (prior commit persist)
open CancelClockLookup (number)
open CancelClockService (now)
open CancelPriorBank (state)
variable {z post : SvmState} {ctx : Ptr}
open CancelPriorStart (before finish)
open CancelClockLookup (order addr)
open IndividualRead (terms Codec)
open PackedBytes (atOffset)
open RestingBalance (opened)


open CancelSoloRule (Request Eligible)
open CancelSoloLaunch (Ready Service)
open CancelFinishBranch (assess required)
open PlacementMemberKeep (Local)
open CancelIsolatedSelection (Chosen)
variable {supply : RiskWire.Keys} {dom pid first num clock : Ptr}
open CancelSoloInput (request Canonical)
open CancelFinishBoth (Check)
open CancelSoloTrack (marked)
open CancelFinishInput (row)
open CancelFinishRelease (Written rev)
open CancelFinishBranch (available)
open CancelFinishCommit (posted)
open CancelCrossReleaseRule (debit)
open CancelRenewTable (Edit serialized)
open CancelRenewInput (Context)
open CancelSoloBranch (visits)
variable {used : List Key} {a r l : Ptr} {ip rec layout : Raw}
open CancelRenewPrefix (prefixFrame)
open CancelRenewPosted (Posted charge changed Answers)

def project (s : SvmState) (p len i : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :=
  (List.range' 7 (xs.length-7)).map fun j =>
    let original := BankTable.record s p xs j
    if j = 7+i.toNat then CancelMovementSlot.changed original (charge s p len xs packed)
    else original

variable (h : Posted s w p len ctx i xs e packed used)
include h

/-- Compute the entire lookup list before any page access. Only the
selected position changes, and only at the reservation and count. -/
theorem exactRows :
    rest (changed s w p len i xs packed) p xs = project s p len i xs packed := by
  rw [rest,BankWithdrawalTable.segment,project]
  apply List.map_congr_left
  intro j mem
  have bound := List.mem_range'.mp mem
  by_cases hit : j = 7+i.toNat
  · rw [ite_eq_left hit]
    subst j
    have width := h.edit.width
    have len : (CancelMovementSlot.changed (position s p xs i) (charge s p len xs packed)).data.length =
        (descriptor xs (7+i.toNat)).dataLen.toNat :=
      (CancelMovementSlot.preserved width _).1.trans (width.symm.trans BankTable.size)
    exact BankCashImage.updated (s:=s) h.edit.update.data len
  · rw [ite_eq_right hit]
    exact (serialized h.edit).sameRecord j (by omega) hit

theorem decision :
    (∃ out, CancelArrival.run ctx (dataPtr (accPtr p xs 5)) (dataPtr (cursor p xs i))
      (dataPtr (accPtr p xs 3)) (changed s w p len i xs packed) = .ok () out) ↔
      CancelArrivalRule.Allowed e (project s p len i xs packed) (position s p xs i)
        (rows s p xs).exec (rows s p xs).layout := by
  rw [← exactRows h]
  exact CancelArrivalRule.decision h.context

end Program.CancelRenewRows
