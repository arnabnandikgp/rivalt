import CancelSealArrival

namespace Program.CancelSealReach
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (dataPtr)
open CancelGateInput (rows)
open MakerClock (stamp)
open CollectTable (input)
open CancelEntryReached (Reached)
open PlacementContext (base)
variable {s t u v w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env} {keys : Nat → Key}
variable {i : Ptr} {m : Nat} {corrected packed : Bool}
open CancelIsolatedIndex (cursor)
open CancelIsolatedBank (position load)
open CancelWalkBank (Tail)
open CancelIsolatedPath (prior)
open CancelPriorBank (state)
variable {z : SvmState}
open CancelPriorStart (before)
open CancelClockLookup (addr)
open CancelSoloLaunch (Service)
variable {supply : RiskWire.Keys}
open CancelFinishBoth (Check)
open CancelRenewPrefix (prefixFrame)
open CancelRenewPosted (charge changed)
variable {y : SvmState} {k : Key}
variable {ma : Raw}
open CancelRenewBridge (Saved)
open CancelSoloSigned (ReachedService)
open CancelRenewSigned (PageService priorKeys)
open CancelSealPage (original)
open CancelSealArrival (Start ReadyToStore)
open CancelSoloSigned (Rule)

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e packed)
    (mode : byte (rows s p xs).ma 78 = 0)
    (room : 1784 ≤ (stamp u).stackSp.toNat)
    (svc : CancelIsolatedBank.Service s (stamp u) p len xs e)
    (op : load p len xs (stamp u) = .ok i v) (suffix : Tail xs keys)
    (market : ReachedService s u v p len i xs e supply corrected packed)
    (page : PageService s u v p len i xs e corrected packed)
include h got room svc op suffix market page

theorem started (rule : Rule s p len i xs e supply corrected packed)
    (pre : before p (base v) xs i (state v u p len xs i) = .ok () z)
    (check : Check s z w p len i (base v) xs e corrected packed) :
    Start s w p len (base v) i xs packed := by
  have sel := CancelEntryAccount.loaded h got (by omega) svc op
  have level := sel.frame.level
  have chosen := (CancelEntryAccount.chosen h got (by omega) svc
    ⟨suffix.canonical,suffix.original⟩).mp ⟨v,op⟩
  have pending := rule.2.2.1.2
  obtain ⟨_,view,m,cost,keeper⟩ := CancelSoloBranch.receipt h got sel (by omega)
    suffix chosen pending pre (market z pre) check
  obtain ⟨alloc,ptrs⟩ := CancelPriorBank.started got sel (by omega)
  have bank := CancelPriorBank.bank got sel (by omega)
  obtain ⟨_,prior,_⟩ := CancelPriorReceipt.receipt bank pending pre
  have step := prior.level
  have initial := alloc.level
  have endAt := keeper.level
  have bound := CancelPriorGate.cost (state v u p len xs i) (dataPtr (cursor p xs i))
  have start := (CancelRenewPrefix.pointers ptrs bank.limit prior keeper).2
  have atSlot := CancelRenewSigned.postedInput h got (by omega) svc op suffix market page rule pre check
  exact ⟨(CancelRenewTable.words atSlot.edit view bank.pos 152 (by decide)).trans start,by omega⟩

theorem ready (rule : Rule s p len i xs e supply corrected packed)
    (pre : before p (base v) xs i (state v u p len xs i) = .ok () z)
    (check : Check s z w p len i (base v) xs e corrected packed)
    (saved : Saved s w y p len (base v) i xs e packed (priorKeys s p len i xs e supply corrected packed)) :
    ReadyToStore s y p xs :=
  CancelSealArrival.ready got.fixed.bank.input
    (CancelRenewSigned.postedInput h got (by omega) svc op suffix market page rule pre check)
    (started h got room svc op suffix market page rule pre check) saved

end Program.CancelSealReach
