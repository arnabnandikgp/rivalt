import CancelRenewUpdate

namespace Program.CancelRenewBridge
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
open CancelRenewUpdate (Rule Receipt)

def Step (s w y : SvmState) (p len ctx i : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :=
  let a := slots p xs len
  let amount := left (position s p xs i) (row s p len xs packed)
  CancelFinishCommit.update ctx (dataPtr a.ma) (dataPtr a.exec) (dataPtr (cursor p xs i))
    (dataPtr a.layout) amount (changed s w p len i xs packed) = .ok amount y

def Allowed (s : SvmState) (p len i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) (used : List Key) :=
  let b := rows s p xs
  Rule e (position s p xs i) b.ma b.exec b.layout (project s p len i xs packed) used

def Saved (s w y : SvmState) (p len ctx i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) (used : List Key) :=
  let a := slots p xs len
  let b := rows s p xs
  Receipt (changed s w p len i xs packed) y ctx (dataPtr a.ma) (dataPtr a.exec)
    (dataPtr (cursor p xs i)) (dataPtr a.layout) e (position s p xs i)
    b.ma b.exec b.layout (project s p len i xs packed) used

variable (fixed : CancelGateInput.Input s p xs len e)
    (h : Posted s w p len ctx i xs e packed used)
include fixed h

theorem margin :
    BytesAt (changed s w p len i xs packed) (dataPtr (accPtr p xs 4)) (rows s p xs).ma.data ∧
    (dataPtr (accPtr p xs 4)).toNat+1698 ≤ (dataPtr (accPtr p xs 5)).toNat ∧
    ctx.toNat+424 ≤ (dataPtr (accPtr p xs 4)).toNat := by
  have hi := h.context.movement.hi
  have top : (changed s w p len i xs packed).stackSp.toNat ≤ 0x400000000 :=
    Nat.le_trans h.context.movement.view.lo (by omega)
  have bank : BankObserved.Input (changed s w p len i xs packed) p xs len :=
    ⟨(serialized h.edit).serialized,top,Nat.le_trans (by decide) h.context.depth⟩
  have endAt := BankRegion.ends h.edit.bank fixed.ma.index (j:=5) (by decide)
    (Nat.le_of_lt fixed.exec.index)
  rw [fixed.ma.width] at endAt
  have low := CancelEntryBounds.low 4 (by decide) fixed
  refine ⟨CancelRenewFixed.unchanged h.edit bank fixed.ma.index (by decide),?_,by omega⟩
  rw [(BankTable.bound h.edit.bank fixed.exec.index).data]
  exact Nat.le_trans endAt (Nat.le_add_right ..)

theorem decision :
    (∃ y, Step s w y p len ctx i xs packed) ↔ Allowed s p len i xs e packed used := by
  obtain ⟨im,sep,low⟩ := margin fixed h
  unfold Allowed
  rw [← CancelRenewRows.exactRows h]
  exact CancelRenewUpdate.decision h.context im (CancelGateInput.images fixed).maSize sep low _

theorem receipt (ok : Step s w y p len ctx i xs packed) :
    Allowed s p len i xs e packed used ∧ Saved s w y p len ctx i xs e packed used := by
  obtain ⟨im,sep,low⟩ := margin fixed h
  unfold Allowed Saved
  rw [← CancelRenewRows.exactRows h]
  exact CancelRenewUpdate.receipt h.context im (CancelGateInput.images fixed).maSize sep low ok

end Program.CancelRenewBridge
