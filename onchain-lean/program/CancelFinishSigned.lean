import CancelFinishBoth

namespace Program.CancelFinishSigned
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

open CancelFinishInput (Context address row)
open CancelRightsBranch (needs)
open CancelClockService (slot)
open CancelFinishBranch (release assess available required)
open CancelCrossReleaseRule (debit)
open RestingBalance (held)
open CancelFundsRead (Allowed)
variable {x ma a q revision next : Ptr} {actor : Key} {margin ip old : Raw}
open CancelFinishAmount (total left Ready)
variable {r l : Ptr}
open CancelFinishCommit (posted update)
open CancelFinishRelease (Written rev)
open CancelIsolatedSelection (Chosen)
open CancelPriorReceipt (Accepted)
open CancelFinishBoth (Check)
variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e packed)
    (mode : byte (rows s p xs).ma 78 = 0)
    (room : 1256 ≤ (stamp u).stackSp.toNat)
    (svc : CancelIsolatedBank.Service s (stamp u) p len xs e)
    (op : load p len xs (stamp u) = .ok i v) (suffix : Tail xs keys)
include h got mode room svc op suffix

/-- The initial membership and reservation gates follow from success.
In particular the pending-order premise can be dropped. The keeper,
arrival, sequence and order stores still have to complete. -/
theorem complete :
    CancelEntry.run corrected p height s = .ok () post ↔
    Accepted (position s p xs i) (rows s p xs).exec (rows s p xs).layout ∧
    available s p len xs packed ∧
    Ready (row s p len xs packed) (position s p xs i) (rev s p len xs) ∧
    ∃ z w, before p (base v) xs i (state v u p len xs i) = .ok () z ∧
      Check s z w p len i (base v) xs e corrected packed ∧
      Written s w post p len tail i (base v) xs e packed := by
  obtain ⟨sel,space,eq⟩ := CancelPriorSigned.selected (corrected:=corrected) h got mode
    (by omega) svc op
  have lev := sel.frame.level
  have enough : 1144 ≤ v.stackSp.toNat := by omega
  have bank := CancelPriorBank.bank got sel space
  have chosen := (CancelEntryAccount.chosen h got (by omega) svc
    ⟨suffix.canonical,suffix.original⟩).mp ⟨v,op⟩
  rw [eq,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨z,first,last⟩
    obtain ⟨live,ready,w,check,done⟩ := (CancelFinishBoth.decision (corrected:=corrected)
      (post:=post) got sel enough h suffix chosen first).mp last
    have prior := (CancelPriorReceipt.receipt bank ready.2 first).1
    exact ⟨prior,live,ready,z,w,first,check,done⟩
  · rintro ⟨_,live,ready,z,w,first,check,done⟩
    exact ⟨z,first,(CancelFinishBoth.decision (corrected:=corrected)
      (post:=post) got sel enough h suffix chosen first).mpr ⟨live,ready,w,check,done⟩⟩

theorem refused
    (denied : ¬ (Accepted (position s p xs i) (rows s p xs).exec (rows s p xs).layout ∧
      available s p len xs packed ∧
      Ready (row s p len xs packed) (position s p xs i) (rev s p len xs))) :
    ∃ code t, CancelEntry.run corrected p height s = .err code t ∧
      OwnerReceipt.visible s (CancelEntry.run corrected p height s) = s := by
  apply BankShape.rollback
  rintro ⟨_,ok⟩
  obtain ⟨prior,active,ready,_⟩ := (complete h got mode room svc op suffix).mp ok
  exact denied ⟨prior,active,ready⟩

end Program.CancelFinishSigned
