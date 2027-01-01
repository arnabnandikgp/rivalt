import CancelFinishAmount

namespace Program.CancelFinishCommit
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

def update (ctx ma r a l next : Ptr) : SolanaM Ptr := do
  CancelArrival.run ctx r a l
  let done := PlacementExtras.complete (← loadU64 ctx 24) (← loadU64 ctx 32)
  CancelSequence.advance ma r done
  return next

def posted (s : SvmState) (a : Ptr) (old : Raw) :=
  CancelSlotResult.written s (a+53) (debit old)

theorem split :
    commit ctx ma r a l tail revision (total ip) =
      (do
        let balance ← CancelFunds.release tail revision (total ip)
        let pos ← inputAddr (a+53) 96
        CancelSlot.change pos (total ip-balance)
        update ctx ma r a l balance : SolanaM Ptr) := rfl

variable (input : CancelFinishInput.Input s x ma a q tail actor margin ip old)
    (high : 0x400000000 ≤ a.toNat)
include input high

theorem decision :
    commit ctx ma r a l tail revision (total ip) s = .ok next t ↔
      Ready old ip revision ∧
      update ctx ma r a l (left ip old) (posted s a old) = .ok next t := by
  rw [split,bind_ok_iff]
  constructor
  · rintro ⟨value,v,debitOp,rest⟩
    obtain ⟨allowed,rfl,rfl⟩ := (CancelFinishAmount.releaseIff input).mp debitOp
    rw [bind (CancelFinishAmount.address input high),(CancelFinishAmount.sub allowed).1,
      bind_ok_iff,OwnerContext.one] at rest
    obtain ⟨w,change,post⟩ := rest
    obtain ⟨pending,rfl⟩ := (CancelFinishAmount.change input allowed).mp change
    exact ⟨⟨allowed,pending⟩,post⟩
  · rintro ⟨⟨allowed,pending⟩,post⟩
    refine ⟨left ip old,s,(CancelFinishAmount.releaseIff input).mpr ⟨allowed,rfl,rfl⟩,?_⟩
    rw [bind (CancelFinishAmount.address input high),(CancelFinishAmount.sub allowed).1,
      bind_ok_iff,OwnerContext.one]
    exact ⟨_,(CancelFinishAmount.change input allowed).mpr ⟨pending,rfl⟩,post⟩

theorem written (ok : commit ctx ma r a l tail revision (total ip) s = .ok next t) :
    Ready old ip revision ∧
    CancelSlot.change (a+53) (debit old) s = .ok () (posted s a old) ∧
    StoreImage.Updated s (posted s a old) a (CancelMovementSlot.changed ip (debit old)).data ∧
    CancelMovementSlot.count (CancelMovementSlot.changed ip (debit old))+1 =
      CancelMovementSlot.count ip ∧
    (debit old).toNat = held old (terms old) ∧
    (left ip old).toNat + held old (terms old) = (total ip).toNat := by
  have good := ((decision input high).mp ok).1
  have change := (CancelFinishAmount.change (t:=posted s a old) input good.1).mpr ⟨good.2,rfl⟩
  obtain ⟨out,count,_⟩ := CancelMovementSlot.slot input.position input.size change
  have eq := (CancelFinishAmount.sub good.1).2
  have le := good.1.2.2
  refine ⟨good,change,out,count,eq,?_⟩
  rw [left,u64_sub_toNat_noWrap (by omega),eq];omega

theorem after (ok : commit ctx ma r a l tail revision (total ip) s = .ok next t) :
    next = left ip old ∧ ∃ u, CancelArrival.run ctx r a l (posted s a old) = .ok () u ∧
      PlacementExtras.complete (u.readU64 (ctx+24)) (u.readU64 (ctx+32)) = true ∧
      CancelSequence.advance ma r true u = .ok () t := by
  have run := ((decision input high).mp ok).2
  rw [update,bind_ok_iff,OwnerContext.one] at run
  obtain ⟨u,arrive,last⟩ := run
  rw [bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),
    bind_ok_iff,OwnerContext.one] at last
  obtain ⟨v,step,done⟩ := last
  have covered := CancelSequenceResult.complete step
  rw [covered] at step
  rw [pure_ok_iff] at done
  obtain ⟨rfl,rfl⟩ := done
  exact ⟨rfl,u,arrive,covered,step⟩

end Program.CancelFinishCommit
