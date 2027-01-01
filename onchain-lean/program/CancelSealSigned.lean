import CancelSealReach

namespace Program.CancelSealSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CancelGateInput (rows)
open MakerClock (stamp)
open CollectTable (input)
open CancelEntryReached (Reached)
open PlacementContext (base)
variable {s t u v w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env} {keys : Nat → Key}
variable {i : Ptr} {corrected packed : Bool}
open CollectSequence (refused)
open CancelIsolatedBank (position load)
open CancelWalkBank (Tail)
open CancelIsolatedPath (prior)
variable {z post : SvmState}
open CancelClockLookup (order)
open CancelSoloLaunch (Service)
open CancelFinishBranch (required)
variable {supply : RiskWire.Keys}
variable {a : Ptr}
open CancelRenewPosted (Posted)
variable {y : SvmState}
variable {ma : Raw}
open CancelRenewBridge (Saved)
open CancelSoloSigned (ReachedService)
open CancelRenewSigned (Store Required PageService priorKeys)
open CancelSealOrder (Output)
open CancelSealPage (original)

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e packed)
    (mode : byte (rows s p xs).ma 78 = 0)
    (room : 1784 ≤ (stamp u).stackSp.toNat)
    (svc : CancelIsolatedBank.Service s (stamp u) p len xs e)
    (op : load p len xs (stamp u) = .ok i v) (suffix : Tail xs keys)
    (market : ReachedService s u v p len i xs e supply corrected packed)
    (page : PageService s u v p len i xs e corrected packed)
include h got room svc op suffix market page mode

/-- Once a position has been selected, the rule for isolated cancellation
depends only on the original records and the external service contract.
No successful prior check, movement, sequence write or final store is
required as a hypothesis. -/
theorem decision :
    (∃ post, CancelEntry.run corrected p height s = .ok () post) ↔
      Required s p len i xs e supply corrected packed := by
  have equiv := fun post =>
    CancelRenewSigned.complete (post:=post) h got mode (by omega) svc op suffix market page
  constructor
  · rintro ⟨post,ok⟩
    exact ((equiv post).mp ok).1
  · intro rule
    have sel := CancelEntryAccount.loaded h got (by omega) svc op
    have level := sel.frame.level
    have context := CancelPriorBank.bank got sel (by omega)
    have pending := rule.1.2.2.1.2
    obtain ⟨z,pre⟩ := (CancelPriorReceipt.complete context pending).mpr rule.1.1
    obtain ⟨w,check⟩ := (CancelSoloSigned.keeper h got (by omega) svc op suffix market pending
      (z:=z) pre).mpr rule.1.2.2.2
    have bank := CancelRenewSigned.postedInput h got (by omega) svc op suffix market page
      rule.1 pre check
    obtain ⟨y,step⟩ := (CancelRenewBridge.decision got.fixed.bank.input bank).mpr rule.2
    have saved := (CancelRenewBridge.receipt got.fixed.bank.input bank step).2
    have ready := CancelSealReach.ready h got room svc op suffix market page rule.1 pre check saved
    obtain ⟨post,last,_⟩ := CancelSealOrder.stored got ready.order ready.above ready.room i
    exact ⟨post,(equiv post).mpr ⟨rule,z,w,y,pre,check,bank,step,saved,last⟩⟩

theorem receipt (ok : CancelEntry.run corrected p height s = .ok () post) :
    Required s p len i xs e supply corrected packed ∧
    ∃ w y, Posted s w p len (base v) i xs e packed (priorKeys s p len i xs e supply corrected packed) ∧
      Saved s w y p len (base v) i xs e packed (priorKeys s p len i xs e supply corrected packed) ∧
      Output s y post p len i xs e packed := by
  obtain ⟨rule,z,w,y,pre,check,bank,_,saved,last⟩ :=
    (CancelRenewSigned.complete h got mode (by omega) svc op suffix market page).mp ok
  have ready := CancelSealReach.ready h got room svc op suffix market page rule.1 pre check saved
  obtain ⟨out,wrote,result⟩ := CancelSealOrder.stored got ready.order ready.above ready.room i
  unfold Store at last wrote
  rw [last] at wrote
  cases wrote
  exact ⟨rule,w,y,bank,saved,result⟩

theorem refused :
    (∃ code t, CancelEntry.run corrected p height s = .err code t ∧
      OwnerReceipt.visible s (CancelEntry.run corrected p height s) = s) ↔
    ¬Required s p len i xs e supply corrected packed := by
  refine ⟨?_,CancelRenewSigned.refused h got mode (by omega) svc op suffix market page⟩
  rintro ⟨_,_,err,_⟩ yes
  obtain ⟨_,ok⟩ := (decision h got mode room svc op suffix market page).mpr yes
  rw [err] at ok
  contradiction

end Program.CancelSealSigned
