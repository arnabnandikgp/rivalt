import CancelRenewRows
import PlacementVisits

namespace Program.CancelRenewVisits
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

def mask (w : SvmState) (ctx : Ptr) :=
  PlacementExtras.complete (w.readU64 (ctx+24)) (w.readU64 (ctx+32))

def Consumed (e : Governance.Env) (ip rec layout : Raw) (extra : List Raw) (used : List Key) :=
  ∀ x ∈ extra, x.account.key ∈ used ∨
    (target ip = 1 ∧ Venue.Tick.pageKey e layout (shard rec) (site ip layout) = some x.account.key)

variable (change : Changed t u w ctx r a l e ip rec layout extra used g)
include change

theorem consumed : mask w ctx = true ↔ Consumed e ip rec layout extra used := by
  rw [mask,change.count,change.mask,Consumed]
  by_cases live : target ip = 1
  · obtain ⟨_,k,_,_,_,_,_,hit,arrival,_⟩ := change.live live
    have v := arrival.view
    rw [PlacementVisits.complete v.size v.cap v.tracked]
    simp only [live,hit.1,true_and,Option.some.injEq,List.mem_cons]
    exact forall_congr' fun x => forall_congr' fun _ => by rw [or_comm,eq_comm (a:=x.account.key)]
  · have v := (change.movement.idle live).2
    rw [PlacementVisits.complete v.size v.cap v.tracked]
    simp [live]

/-- Arrival can touch the record and a page that follows it. None of
the bytes of a preceding margin account can be changed by this step. -/
theorem beforeRecord {j : Ptr} (ge : ctx.toNat+424 ≤ j.toNat) (lt : j.toNat < r.toNat)
    (endAt : r.toNat+124 ≤ 2^64) : w.mem j = t.mem j := by
  have pos : (r+81).toNat = r.toNat+81 := u64_add_ofNat_toNat_noWrap (k:=81) (by omega)
  refine change.effect.keep j ge (by unfold inSpanNat;omega) ?_
  intro live
  obtain ⟨_,_,_,_,_,_,_,_,_,bank,_⟩ := change.live live
  have lay := TickCounter.layout bank.cell.data bank.cell.size bank.cell.off
  have apart := bank.apart
  rw [bank.page]
  exact TickHandoff.outsidePage lay (by unfold inSpanNat;omega)

end Program.CancelRenewVisits
