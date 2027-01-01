import CancelSoloBranch

namespace Program.CancelSoloSigned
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
open CancelSoloBranch (Answers Permit visits)
open CancelPriorReceipt (Accepted)

def Rule (s : SvmState) (p len i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (supply : RiskWire.Keys) (corrected packed : Bool) :=
  Accepted (position s p xs i) (rows s p xs).exec (rows s p xs).layout ∧
  available s p len xs packed ∧
  CancelFinishAmount.Ready (row s p len xs packed) (position s p xs i) (rev s p len xs) ∧
  Permit (request s p xs i e supply) (required corrected packed s p len xs e)

def ReachedService (s u v : SvmState) (p len i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (supply : RiskWire.Keys) (corrected packed : Bool) :=
  ∀ z, before p (base v) xs i (state v u p len xs i) = .ok () z →
    Answers (request s p xs i e supply) z (base v) (dataPtr (cursor p xs i))
      (required corrected packed s p len xs e)

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e packed)
    (mode : byte (rows s p xs).ma 78 = 0)
    (room : 1256 ≤ (stamp u).stackSp.toNat)
    (svc : CancelIsolatedBank.Service s (stamp u) p len xs e)
    (op : load p len xs (stamp u) = .ok i v) (suffix : Tail xs keys)
    (market : ReachedService s u v p len i xs e supply corrected packed)
include h got mode room svc op suffix market

omit mode in
/-- The keeper check can finish exactly when its independent single
position rule permits it. An owner, delegate or expiry bypass does
not need any of these address answers. -/
theorem keeper (pending : 0 < CancelMovementSlot.count (position s p xs i))
    (pre : before p (base v) xs i (state v u p len xs i) = .ok () z) :
    (∃ w, Check s z w p len i (base v) xs e corrected packed) ↔
    Permit (request s p xs i e supply) (required corrected packed s p len xs e) := by
  have sel := CancelEntryAccount.loaded h got (by omega) svc op
  have lev := sel.frame.level
  have chosen := (CancelEntryAccount.chosen h got (by omega) svc
    ⟨suffix.canonical,suffix.original⟩).mp ⟨v,op⟩
  exact CancelSoloBranch.decision h got sel (by omega) suffix chosen pending pre (market z pre)

theorem complete :
    CancelEntry.run corrected p height s = .ok () post ↔
    Rule s p len i xs e supply corrected packed ∧
    ∃ z w, before p (base v) xs i (state v u p len xs i) = .ok () z ∧
      Check s z w p len i (base v) xs e corrected packed ∧
      View w (base v) (rest s p xs) (visits (request s p xs i e supply)
        (required corrected packed s p len xs e) [target s p xs]) ∧
      (∃ n, n ≤ 336 ∧ CollectView.Effect z w (base v) n) ∧
      Written s w post p len tail i (base v) xs e packed := by
  rw [CancelFinishSigned.complete h got mode room svc op suffix]
  constructor
  · rintro ⟨prior,live,ready,z,w,pre,check,last⟩
    have sel := CancelEntryAccount.loaded h got (by omega) svc op
    have lev := sel.frame.level
    have chosen := (CancelEntryAccount.chosen h got (by omega) svc
      ⟨suffix.canonical,suffix.original⟩).mp ⟨v,op⟩
    obtain ⟨permit,view,fr⟩ := CancelSoloBranch.receipt h got sel (by omega) suffix chosen
      ready.2 pre (market z pre) check
    exact ⟨⟨prior,live,ready,permit⟩,z,w,pre,check,view,fr,last⟩
  · rintro ⟨⟨prior,live,ready,_⟩,z,w,pre,check,_,_,last⟩
    exact ⟨prior,live,ready,z,w,pre,check,last⟩

theorem refused (no : ¬Rule s p len i xs e supply corrected packed) :
    ∃ code t, CancelEntry.run corrected p height s = .err code t ∧
      OwnerReceipt.visible s (CancelEntry.run corrected p height s) = s := by
  apply BankShape.rollback
  rintro ⟨_,ok⟩
  exact no ((complete h got mode room svc op suffix market).mp ok).1

end Program.CancelSoloSigned
