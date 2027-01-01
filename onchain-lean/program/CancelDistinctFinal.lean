import CancelDistinctSigned

namespace Program.CancelDistinctFinal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelIsolatedSelection (Chosen)
open CancelRenewSigned (Required priorKeys)
open CancelSealFull (Receipt)
open CancelChooseSlot (Permitted)
open CancelChooseAuth (Gate)
variable {s t u v post : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env} {keys : Nat → Key} {corrected : Bool}
variable {rt : StartRule.Runtime} {supplyFn : Ptr → RiskWire.Keys}
open CancelIsolatedIndex (Original)
open CancelDistinctSigned (Runtime unique)

variable (h : Runtime s p len height xs e rt keys supplyFn corrected)
    (tag : (BankWire.message s p xs len).take 8 = CancelShape.selector true)
include h tag

theorem original (ok : CancelEntry.run corrected p height s = .ok () post) :
    Original xs := by
  obtain ⟨b,t,u,tail,got,_⟩ := (CancelEntryReached.success h.bank h.time).mp ok
  have gate := (CancelChooseAuth.handoff h.bank h.time h.order).mp ⟨t,u,tail,got⟩
  have form := CancelChoosePacked.form tag gate
  subst b
  exact CancelDistinctSigned.original h (CancelChooseAuth.packedMode gate) ok

theorem decision :
    (∃ post, CancelEntry.run corrected p height s = .ok () post) ↔
      Original xs ∧ Gate s p len height xs e rt true ∧ Permitted s p len xs e supplyFn corrected true := by
  constructor
  · rintro ⟨post,ok⟩
    have valid := original h tag ok
    exact ⟨valid,(CancelChoosePacked.decision (unique h valid) tag).mp ⟨_,ok⟩⟩
  · rintro ⟨valid,allow⟩
    exact (CancelChoosePacked.decision (unique h valid) tag).mpr allow

theorem complete (ok : CancelEntry.run corrected p height s = .ok () post) :
    Original xs ∧ Gate s p len height xs e rt true ∧
    ∃ i ctx, Chosen s p xs e i ∧ Required s p len i xs e (supplyFn i) corrected true ∧
      Receipt s post p len ctx i xs e true (priorKeys s p len i xs e (supplyFn i) corrected true) := by
  have valid := original h tag ok
  exact ⟨valid,CancelChoosePacked.complete (unique h valid) tag ok⟩

theorem refused :
    (∃ code v, CancelEntry.run corrected p height s = .err code v ∧
      OwnerReceipt.visible s (CancelEntry.run corrected p height s) = s) ↔
    ¬(Original xs ∧ Gate s p len height xs e rt true ∧ Permitted s p len xs e supplyFn corrected true) := by
  rw [← decision h tag]
  refine ⟨?_,BankShape.rollback⟩
  rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
  rw [err] at ok
  contradiction

end Program.CancelDistinctFinal
