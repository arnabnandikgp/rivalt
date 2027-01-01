import CancelTogetherDecision

namespace Program.CancelTogetherFinal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (dataPtr)
open CancelGateInput (rows)
variable {s t u post : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env} {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
variable {corrected : Bool} {rt : StartRule.Runtime} {supplyFn : Ptr → RiskWire.Keys}

open CancelRenewSigned (Required priorKeys)
open CancelIsolatedBank (position)
open CancelTogetherDecision (Runtime Accept)
open CancelOnceHold (Released)

theorem stale {y post : SvmState} {a revision amount : Ptr} {flag : Bool} {old : Raw}
    (codec : IndividualRead.Codec old)
    (out : CancelPosted.Posted y post a old revision amount flag false) (total : Ptr) :
    CancelFunds.release (PackedBytes.atOffset a (IndividualRead.terms old)) revision total post =
      .err 6025 post := by
  have bound : IndividualRead.terms (CancelFinal.after old revision flag false)+57 ≤
      (CancelFinal.after old revision flag false).data.length := by
    rw [out.effect.length,out.effect.offset]
    exact IndividualRead.room codec
  rw [← out.effect.offset]
  apply CancelDenied.denied out.receipt.bytes bound
  intro ok
  have eq := ok.1
  rw [out.effect.next] at eq
  have same := congrArg (fun x : Ptr => x-revision) eq
  rw [UInt64.add_comm,UInt64.add_sub_cancel,UInt64.sub_self] at same
  exact (by decide : (1 : Ptr) ≠ 0) same

def isolated (s post : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (supplyFn : Ptr → RiskWire.Keys) (corrected : Bool) :=
  ∃ i ctx, CancelIsolatedSelection.Chosen s p xs e i ∧
    Required s p len i xs e (supplyFn i) corrected false ∧
    CancelSealFull.Receipt s post p len ctx i xs e false
      (priorKeys s p len i xs e (supplyFn i) corrected false) ∧
    Released (position s p xs i) (position post p xs i) (CancelFinishInput.row s p len xs false) ∧
    ∀ total, CancelFunds.release
      (PackedBytes.atOffset (dataPtr (accPtr p xs 6)) (IndividualRead.terms (CancelFinishInput.row s p len xs false)))
      (CancelFinishRelease.rev s p len xs) total post = .err 6025 post

variable (h : Runtime s p len height xs e rt keys supplyFn dir map corrected)
    (tag : (BankWire.message s p xs len).take 8 = CancelShape.selector false)
include h tag

theorem complete (ok : CancelEntry.run corrected p height s = .ok () post) :
    Accept s p len height xs e rt supplyFn dir map corrected ∧
    if byte (rows s p xs).ma 78 = 0 then isolated s post p len xs e supplyFn corrected
    else CancelTogetherCross.Receipt s post p len xs e corrected dir map := by
  have yes := (CancelTogetherDecision.decision h tag).mp ⟨post,ok⟩
  obtain ⟨t,u,tail,got⟩ := (CancelChooseAuth.handoff h.bank h.time h.order).mpr yes.2.1
  refine ⟨yes,?_⟩
  split
  · rename_i mode
    obtain ⟨_,b,i,ctx,gate,hit,rule,out⟩ :=
      CancelDistinctSigned.complete (h.isolated mode) mode ok
    have form := CancelTogetherDecision.form tag gate
    subst b
    refine ⟨i,ctx,hit,rule,out,CancelOnceHold.released got rule out,?_⟩
    intro total
    obtain ⟨w,d,z,y,g,_,_,_,stored,_⟩ := out.stages
    simp only [CancelSealOrder.Output,CancelSealOrder.WrittenOrder,Bool.false_eq_true,ite_false] at stored
    exact stale (y:=y) (amount:=CancelFinishAmount.left (position s p xs i)
      (CancelFinishInput.row s p len xs false))
      (flag:=CancelEntryIsolated.expired s p len xs e false) got.fixed.lookup.codec stored total
  · rename_i mode
    have cap := CancelTogetherBound.bounded h.bank got mode ok
    have svc := h.cross mode t u tail got cap
    exact CancelTogetherCross.complete h.bank got mode (h.room mode)
      (fun n o => (svc n o).1) (fun n o => (svc n o).2) ok

end Program.CancelTogetherFinal
