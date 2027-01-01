import CancelSealBank

namespace Program.CancelSealFull
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CancelGateInput (rows)
open MakerClock (stamp)
open CollectTable (input)
open CancelEntryReached (Reached)
open PlacementContext (base)
variable {s t u v w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env} {keys : Nat → Key}
variable {i : Ptr} {m : Nat} {corrected packed : Bool}
open CollectSequence (refused)
open CancelIsolatedBank (position load)
open CancelWalkBank (Tail)
open CancelPriorBank (state)
variable {z post : SvmState} {ctx : Ptr}
open CancelPriorStart (before)
open CancelClockLookup (order)
open CancelSoloLaunch (Service)
variable {supply : RiskWire.Keys}
open CancelFinishBoth (Check)
variable {used : List Key} {layout : Raw}
open CancelRenewPrefix (prefixFrame)
open CancelRenewPosted (Posted)
variable {d y : SvmState} {g : Nat}
open CancelRenewSequence (Bumped)
variable {ma : Raw}
open CancelRenewBridge (Saved)
open CancelSoloSigned (ReachedService)
open CancelRenewSigned (Store Required PageService priorKeys)
open CancelSealOrder (Output)
open CancelSealPage (data original)
open CancelSoloSigned (Rule)
open CancelSealArrival (Movement)
open CancelSealWrites (writes)

structure Receipt (s post : SvmState) (p len ctx i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) (used : List Key) : Prop where
  preserved : BankRetain.Preserved (input s) post p xs len (writes s p i xs e)
  stages : ∃ w d z y g, Posted s w p len ctx i xs e packed used ∧
    Movement s w d z p len ctx i xs e packed used g ∧
    Bumped z y (data p xs 4) (data p xs 5) (position s p xs i)
      (rows s p xs).ma (rows s p xs).exec (rows s p xs).layout g ∧
    Output s y post p len i xs e packed ∧
    traceOf post = traceOf (OwnerTriple.logged s (CancelSealSignal.events s p len i xs e packed g)) ∧
    CancelSealArrival.Start s w p len ctx i xs packed

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e packed)
    (mode : byte (rows s p xs).ma 78 = 0)
    (room : 1784 ≤ (stamp u).stackSp.toNat)
    (svc : CancelIsolatedBank.Service s (stamp u) p len xs e)
    (op : load p len xs (stamp u) = .ok i v) (suffix : Tail xs keys)
    (market : ReachedService s u v p len i xs e supply corrected packed)
    (page : PageService s u v p len i xs e corrected packed)
include h got room svc op suffix market

theorem quiet (rule : Rule s p len i xs e supply corrected packed)
    (pre : before p (base v) xs i (state v u p len xs i) = .ok () z)
    (check : Check s z w p len i (base v) xs e corrected packed) :
    traceOf w = traceOf s := by
  have sel := CancelEntryAccount.loaded h got (by omega) svc op
  have level := sel.frame.level
  have chosen := (CancelEntryAccount.chosen h got (by omega) svc
    ⟨suffix.canonical,suffix.original⟩).mp ⟨v,op⟩
  have pending := rule.2.2.1.2
  obtain ⟨_,_,m,cost,keeper⟩ := CancelSoloBranch.receipt h got sel (by omega)
    suffix chosen pending pre (market z pre) check
  obtain ⟨⟨_,fr⟩,_⟩ := prefixFrame got sel (by omega) pending pre cost keeper
  exact (compose got.fixed.bank.frame (compose sel.frame fr)).trace

include mode page

theorem complete (ok : CancelEntry.run corrected p height s = .ok () post) :
    Required s p len i xs e supply corrected packed ∧
    Receipt s post p len (base v) i xs e packed (priorKeys s p len i xs e supply corrected packed) := by
  obtain ⟨rule,z,w,y,pre,check,bank,_,saved,last⟩ :=
    (CancelRenewSigned.complete h got mode (by omega) svc op suffix market page).mp ok
  have start := CancelSealReach.started h got room svc op suffix market page rule.1 pre check
  have silent := quiet h got room svc op suffix market rule.1 pre check
  have ready := CancelSealArrival.ready got.fixed.bank.input bank start saved
  obtain ⟨out,wrote,result⟩ := CancelSealOrder.stored got ready.order ready.above ready.room i
  unfold Store at last wrote
  rw [last] at wrote
  cases wrote
  unfold Saved at saved
  rw [← CancelRenewRows.exactRows bank] at saved
  obtain ⟨d,x,g,move,bump⟩ := saved
  obtain ⟨kept,trace⟩ := CancelSealBank.bank got bank start (d:=d) (z:=x) (g:=g)
    move bump result silent
  exact ⟨rule,kept,w,d,x,y,g,bank,move,bump,result,trace,start⟩

theorem refused :
    (∃ code t, CancelEntry.run corrected p height s = .err code t ∧
      OwnerReceipt.visible s (CancelEntry.run corrected p height s) = s) ↔
    ¬Required s p len i xs e supply corrected packed :=
  CancelSealSigned.refused h got mode room svc op suffix market page

end Program.CancelSealFull
