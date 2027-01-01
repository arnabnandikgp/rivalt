import CancelFinishCommit

namespace Program.CancelFinishRelease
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

def rev (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  CancelShape.revision (BankWire.message s p xs len)

def Written (s z post : SvmState) (p len tail i ctx : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) :=
  let a := slots p xs len
  let pos := dataPtr (cursor p xs i)
  let old := row s p len xs packed
  let amount := left (position s p xs i) old
  ∃ w, update ctx (dataPtr a.ma) (dataPtr a.exec) pos (dataPtr a.layout) amount
      (posted z pos old) = .ok amount w ∧
    persist (dataPtr a.order) (number s p len xs packed) tail (rev s p len xs)
      amount (expired s p len xs e packed) packed w = .ok () post

variable (input : Context s z p len tail xs packed i)
    (high : 0x400000000 ≤ (dataPtr (cursor p xs i)).toNat)
include input high

theorem decision :
    release packed p len tail i xs e s ctx z = .ok () post ↔
    Ready (row s p len xs packed) (position s p xs i) (rev s p len xs) ∧
    Written s z post p len tail i ctx xs e packed := by
  rw [release,bind_ok_iff]
  constructor
  · rintro ⟨next,w,op,last⟩
    obtain ⟨rfl,_⟩ := CancelFinishCommit.after input high op
    obtain ⟨ok,step⟩ := (CancelFinishCommit.decision input high).mp op
    exact ⟨ok,w,step,last⟩
  · rintro ⟨ok,w,step,last⟩
    exact ⟨_,w,(CancelFinishCommit.decision input high).mpr ⟨ok,step⟩,last⟩

theorem updated (done : release packed p len tail i xs e s ctx z = .ok () post) :
    let ip := position s p xs i
    let old := row s p len xs packed
    let pos := dataPtr (cursor p xs i)
    StoreImage.Updated z (posted z pos old) pos (CancelMovementSlot.changed ip (debit old)).data ∧
    CancelMovementSlot.count (CancelMovementSlot.changed ip (debit old))+1 =
      CancelMovementSlot.count ip ∧
    (debit old).toNat = held old (terms old) ∧
    (left ip old).toNat + held old (terms old) = (total ip).toNat := by
  rw [release,bind_ok_iff] at done
  obtain ⟨next,w,op,last⟩ := done
  exact (CancelFinishCommit.written input high op).2.2

end Program.CancelFinishRelease
