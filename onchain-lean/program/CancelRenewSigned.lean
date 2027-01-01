import CancelRenewBridge

namespace Program.CancelRenewSigned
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
open CancelIsolatedBank (position load)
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
open CancelRenewRows (project)
open CancelArrivalReceipt (Changed)
open CancelMovementBranch (target)
open PlacementSite (site shard)
variable {d y : SvmState} {extra : List Raw} {g : Nat} {k : Key} {raw : Raw}
open CancelRenewVisits (mask Consumed beforeRecord consumed)
open CancelSequenceWire (raised)
open CancelArrivalFrame (location)
open TickRecord (update)
open CancelRenewSequence (Bumped Permit)
open CancelArrivalRule (Allowed)
variable {q next : Ptr} {ma : Raw}
open CancelFinishAmount (left)
open CancelRenewBridge (Step Saved)
open CancelSoloSigned (ReachedService)

def priorKeys (s : SvmState) (p len i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (supply : RiskWire.Keys) (corrected packed : Bool) :=
  visits (request s p xs i e supply) (required corrected packed s p len xs e)
    [CancelIsolatedBank.target s p xs]

def Required (s : SvmState) (p len i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (supply : RiskWire.Keys) (corrected packed : Bool) :=
  CancelSoloSigned.Rule s p len i xs e supply corrected packed ∧
  CancelRenewBridge.Allowed s p len i xs e packed (priorKeys s p len i xs e supply corrected packed)

def PageService (s u v : SvmState) (p len i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (corrected packed : Bool) :=
  ∀ z w, before p (base v) xs i (state v u p len xs i) = .ok () z →
    Check s z w p len i (base v) xs e corrected packed →
    Answers s w p len (base v) i xs e packed

def Store (s y post : SvmState) (p len tail i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) :=
  persist (dataPtr (accPtr p xs 6)) (number s p len xs packed) tail (rev s p len xs)
    (left (position s p xs i) (row s p len xs packed))
    (expired s p len xs e packed) packed y = .ok () post

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e packed)
    (mode : byte (rows s p xs).ma 78 = 0)
    (room : 1552 ≤ (stamp u).stackSp.toNat)
    (svc : CancelIsolatedBank.Service s (stamp u) p len xs e)
    (op : load p len xs (stamp u) = .ok i v) (suffix : Tail xs keys)
    (market : ReachedService s u v p len i xs e supply corrected packed)
    (page : PageService s u v p len i xs e corrected packed)
include h got room svc op suffix market page

theorem postedInput (rule : CancelSoloSigned.Rule s p len i xs e supply corrected packed)
    (pre : before p (base v) xs i (state v u p len xs i) = .ok () z)
    (check : Check s z w p len i (base v) xs e corrected packed) :
    Posted s w p len (base v) i xs e packed (priorKeys s p len i xs e supply corrected packed) := by
  have sel := CancelEntryAccount.loaded h got (by omega) svc op
  have lev := sel.frame.level
  have chosen := (CancelEntryAccount.chosen h got (by omega) svc
    ⟨suffix.canonical,suffix.original⟩).mp ⟨v,op⟩
  have ready := rule.2.2.1
  obtain ⟨_,view,_,cost,keeper⟩ := CancelSoloBranch.receipt h got sel (by omega)
    suffix chosen ready.2 pre (market z pre) check
  exact CancelRenewPosted.result h got sel room suffix ready pre view cost keeper (page z w pre check)

theorem advance (rule : CancelSoloSigned.Rule s p len i xs e supply corrected packed)
    (pre : before p (base v) xs i (state v u p len xs i) = .ok () z)
    (check : Check s z w p len i (base v) xs e corrected packed) :
    (∃ y, Step s w y p len (base v) i xs packed) ↔
      CancelRenewBridge.Allowed s p len i xs e packed (priorKeys s p len i xs e supply corrected packed) :=
  CancelRenewBridge.decision got.fixed.bank.input
    (postedInput h got room svc op suffix market page rule pre check)

include mode

theorem complete :
    CancelEntry.run corrected p height s = .ok () post ↔
    Required s p len i xs e supply corrected packed ∧
    ∃ z w y, before p (base v) xs i (state v u p len xs i) = .ok () z ∧
      Check s z w p len i (base v) xs e corrected packed ∧
      Posted s w p len (base v) i xs e packed (priorKeys s p len i xs e supply corrected packed) ∧
      Step s w y p len (base v) i xs packed ∧
      Saved s w y p len (base v) i xs e packed (priorKeys s p len i xs e supply corrected packed) ∧
      Store s y post p len tail i xs e packed := by
  rw [CancelSoloSigned.complete h got mode (by omega) svc op suffix market]
  constructor
  · rintro ⟨rule,z,w,pre,check,_,_,y,step,last⟩
    have atSlot := postedInput h got room svc op suffix market page rule pre check
    obtain ⟨yes,saved⟩ := CancelRenewBridge.receipt got.fixed.bank.input atSlot (y:=y) step
    exact ⟨⟨rule,yes⟩,z,w,y,pre,check,atSlot,step,saved,last⟩
  · rintro ⟨⟨rule,_⟩,z,w,y,pre,check,_,step,_,last⟩
    have sel := CancelEntryAccount.loaded h got (by omega) svc op
    have lev := sel.frame.level
    have chosen := (CancelEntryAccount.chosen h got (by omega) svc
      ⟨suffix.canonical,suffix.original⟩).mp ⟨v,op⟩
    obtain ⟨_,view,fr⟩ := CancelSoloBranch.receipt h got sel (by omega)
      suffix chosen rule.2.2.1.2 pre (market z pre) check
    exact ⟨rule,z,w,pre,check,view,fr,y,step,last⟩

theorem refused (no : ¬Required s p len i xs e supply corrected packed) :
    ∃ code t, CancelEntry.run corrected p height s = .err code t ∧
      OwnerReceipt.visible s (CancelEntry.run corrected p height s) = s := by
  apply BankShape.rollback
  rintro ⟨_,ok⟩
  exact no ((complete h got mode room svc op suffix market page).mp ok).1

end Program.CancelRenewSigned
