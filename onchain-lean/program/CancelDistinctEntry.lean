import CancelDistinctPost

namespace Program.CancelDistinctEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelAliasMask (Original)
variable {s t u v w z bank : SvmState} {p len : Ptr}
variable {xs : List SerializedAccSpec} {n : Nat}
open CollectTable (input)
variable {i : Ptr}
open AccountView (dataPtr)
open CancelDistinctWindow (Passive)
open CancelGateInput (rows)
open CancelEntryReached (Reached)
open CancelIsolatedIndex (cursor)
open CancelIsolatedBank (position)
open PlacementContext (base)
open CancelPriorStart (finish)
open CancelFinishInput (row)
variable {height tail : Ptr} {e : Governance.Env} {corrected packed : Bool} {post : SvmState}
open CancelDistinctStart (retained)
open CancelFinishCommit (posted)
open PlacementMemberSource (Source)
variable {y : SvmState}
open CancelRenewVisits (mask)
open CancelDistinctFinish (live)
open MakerClock (stamp)
open CancelDistinctStart (retained)

/-- No duplicated witness survives both position selection and the final
visit-mask check. Includes optional keeper assessment and live arrival. -/
theorem original (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e packed)
    (mode : byte (rows s p xs).ma 78 = 0)
    (room : 1784 ≤ (stamp u).stackSp.toNat)
    (svc : CancelIsolatedBank.Service s (stamp u) p len xs e)
    (pass : Passive xs) (ok : CancelEntry.run corrected p height s = .ok () post) :
    CancelIsolatedIndex.Original xs := by
  obtain ⟨i,v,_,sel,rest⟩ := (CancelEntryAccount.success h got (by omega) svc mode).mp ok
  rw [CancelPriorStart.enter,bind_ok_iff,OwnerContext.one] at rest
  obtain ⟨z,pre,finish⟩ := rest
  have level := sel.frame.level
  obtain ⟨w,n,win,deep,accepted,done⟩ :=
    CancelDistinctRelease.through got sel pass (by omega) pre finish
  have input := retained got sel win.view.frame
  have fixed := CancelPriorBank.bank got sel (by omega)
  obtain ⟨ready,y,step,_⟩ := (CancelFinishRelease.decision input fixed.pos).mp done
  have change := (CancelFinishAmount.change
    (t:=posted w (dataPtr (cursor p xs i)) (row s p len xs packed)) input ready.1).mpr ⟨ready.2,rfl⟩
  have high := fixed.pos
  have hi := fixed.limit
  have src : Source w (base v) (dataPtr (cursor p xs i)) (position s p xs i) :=
    ⟨input.position,input.size,accepted.1.1,by omega,win.lo,by omega⟩
  exact CancelDistinctPost.renewed got.fixed.bank.input win hi pass deep sel.hit.1 sel.hit.2.1
    src change step

end Program.CancelDistinctEntry
