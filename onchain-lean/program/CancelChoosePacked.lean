import CancelChooseSigned

namespace Program.CancelChoosePacked
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelGateInput (rows)
open CancelIsolatedSelection (Chosen)
open CancelRenewSigned (Required priorKeys)
open CancelSealFull (Receipt)
open CancelChooseSlot (Permitted)
open CancelChooseAuth (Gate)
variable {s t u v post : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env} {keys : Nat → Key} {corrected packed : Bool}
variable {rt : StartRule.Runtime} {supplyFn : Ptr → RiskWire.Keys}

variable (h : CancelChooseSigned.Runtime s p len height xs e rt keys supplyFn corrected)
    (tag : (BankWire.message s p xs len).take 8 = CancelShape.selector true)
include tag

theorem form (gate : Gate s p len height xs e rt packed) : packed = true := by
  have same := gate.1.1.1.symm.trans tag
  cases packed
  · exact ((by decide : CancelShape.selector false ≠ CancelShape.selector true) same).elim
  · rfl

include h

theorem required (ok : CancelEntry.run corrected p height s = .ok () post) :
    Gate s p len height xs e rt true ∧ byte (rows s p xs).ma 78 = 0 := by
  obtain ⟨b,t,u,tail,got,_⟩ := (CancelEntryReached.success h.bank h.time).mp ok
  have gate := (CancelChooseAuth.handoff h.bank h.time h.order).mp ⟨t,u,tail,got⟩
  have eq := form tag gate
  subst b
  exact ⟨gate,CancelChooseAuth.packedMode gate⟩

/-- A matching eight-byte selector does not imply sufficient instruction
length. The gate must check that separately before reading the order ID. -/
theorem decision :
    (∃ post, CancelEntry.run corrected p height s = .ok () post) ↔
      Gate s p len height xs e rt true ∧ Permitted s p len xs e supplyFn corrected true := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨b,gate,yes⟩ := (CancelChooseSigned.decision h (required h tag ok).2).mp ⟨post,ok⟩
    have eq := form tag gate
    subst b
    exact ⟨gate,yes⟩
  · rintro ⟨gate,rule⟩
    exact (CancelChooseSigned.decision h (CancelChooseAuth.packedMode gate)).mpr ⟨true,gate,rule⟩

theorem complete (ok : CancelEntry.run corrected p height s = .ok () post) :
    Gate s p len height xs e rt true ∧
    ∃ i ctx, Chosen s p xs e i ∧ Required s p len i xs e (supplyFn i) corrected true ∧
      Receipt s post p len ctx i xs e true (priorKeys s p len i xs e (supplyFn i) corrected true) := by
  obtain ⟨b,i,ctx,gate,hit,rule,out⟩ := CancelChooseSigned.complete h (required h tag ok).2 ok
  have eq := form tag gate
  subst b
  exact ⟨gate,i,ctx,hit,rule,out⟩

theorem refused :
    (∃ code v, CancelEntry.run corrected p height s = .err code v ∧
      OwnerReceipt.visible s (CancelEntry.run corrected p height s) = s) ↔
    ¬(Gate s p len height xs e rt true ∧ Permitted s p len xs e supplyFn corrected true) := by
  rw [← decision h tag]
  refine ⟨?_,BankShape.rollback⟩
  rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
  rw [err] at ok
  contradiction

end Program.CancelChoosePacked
