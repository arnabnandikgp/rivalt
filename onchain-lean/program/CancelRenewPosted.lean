import CancelRenewPrefix

namespace Program.CancelRenewPosted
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

def charge (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :=
  debit (row s p len xs packed)

def changed (s w : SvmState) (p len i : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :=
  posted w (dataPtr (cursor p xs i)) (row s p len xs packed)

def Answers (s w : SvmState) (p len ctx i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) :=
  CancelRenewInput.Answers (changed s w p len i xs packed) ctx p i xs e
    (position s p xs i) (rows s p xs).exec (rows s p xs).layout

structure Posted (s w : SvmState) (p len ctx i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) (used : List Key) : Prop where
  edit : Edit s w (changed s w p len i xs packed) p len i (charge s p len xs packed) xs
  context : Context s w (changed s w p len i xs packed) p ctx i (charge s p len xs packed) xs e used

theorem result (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e packed) (sel : Selected s u v p xs e i)
    (room : 1552 ≤ (stamp u).stackSp.toNat) (suffix : Tail xs keys)
    (ready : CancelFinishAmount.Ready (row s p len xs packed) (position s p xs i) (rev s p len xs))
    (op : before p (base v) xs i (state v u p len xs i) = .ok () z)
    (view : View w (base v) (rest s p xs) used)
    (cost : m ≤ 336) (keeper : CollectView.Effect z w (base v) m)
    (answer : Answers s w p len (base v) i xs e packed) :
    Posted s w p len (base v) i xs e packed used := by
  obtain ⟨⟨_,fr⟩,depth,pid,start⟩ := prefixFrame got sel room ready.2 op cost keeper
  have fixed := got.fixed.bank.input
  have full := compose got.fixed.bank.frame (compose sel.frame fr)
  have level := sel.frame.level
  have bank := CancelPriorBank.bank got sel (by omega)
  have accepted := (CancelPriorReceipt.receipt bank ready.2 op).1
  have input := CancelFinishInput.retained got sel fr
  have change : CancelSlot.change (dataPtr (cursor p xs i)+53) (charge s p len xs packed) w =
      .ok () (changed s w p len i xs packed) :=
    (CancelFinishAmount.change input ready.1).mpr ⟨ready.2,rfl⟩
  obtain ⟨update,_,same⟩ := CancelMovementSlot.slot input.position input.size change
  have edit : Edit s w (changed s w p len i xs packed) p len i (charge s p len xs packed) xs :=
    ⟨⟨h.bank.wire,h.bank.low,(CancelWalkBank.witness suffix got).original⟩,h.bank.room,
      BankWithdrawalSlot.stable h.bank full,sel.hit.1,input.size,update,same⟩
  exact ⟨edit,CancelRenewInput.derived edit fixed suffix accepted input.position change view
    bank.limit depth pid start answer⟩

end Program.CancelRenewPosted
