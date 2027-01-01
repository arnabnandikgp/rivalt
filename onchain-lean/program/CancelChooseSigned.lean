import CancelChooseAuth

namespace Program.CancelChooseSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelGateInput (rows)
open MakerClock (stamp)
open CancelEntryReached (Reached)
open PlacementContext (base)
open CancelIsolatedSelection (Chosen)
open CancelWalkBank (Tail)
open CancelRenewSigned (Required priorKeys)
open CancelSealFull (Receipt)
open CancelChooseSlot (Services Permitted)
open CancelChooseAuth (Gate)
variable {s t u v post : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env} {keys : Nat → Key} {corrected packed : Bool}
variable {rt : StartRule.Runtime} {supplyFn : Ptr → RiskWire.Keys}

/-- Assumptions are required only on the branch reached by the
serialized input. No successful dispatch or lookup is supplied. -/
structure Runtime (s : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) (keys : Nat → Key)
    (supplyFn : Ptr → RiskWire.Keys) (corrected : Bool) : Prop where
  bank : CancelGateRaw.Runtime s p xs len e
  time : PlacementBankClock.Runtime s e
  room : 2408 ≤ s.stackSp.toNat
  order : CancelChooseAuth.Service s p len height xs e rt
  suffix : ∀ packed, Gate s p len height xs e rt packed → Tail xs keys
  lookup : ∀ packed t u tail, Reached s t u p len height tail xs e packed →
    CancelIsolatedBank.Service s (stamp u) p len xs e ∧
    Services s u p len xs e supplyFn corrected packed

def Allows (s : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) (supplyFn : Ptr → RiskWire.Keys)
    (corrected : Bool) :=
  ∃ packed, Gate s p len height xs e rt packed ∧ Permitted s p len xs e supplyFn corrected packed

variable (h : Runtime s p len height xs e rt keys supplyFn corrected)
    (mode : byte (rows s p xs).ma 78 = 0)
include h mode

theorem decision :
    (∃ post, CancelEntry.run corrected p height s = .ok () post) ↔
      Allows s p len height xs e rt supplyFn corrected := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨b,t,u,tail,got,_⟩ := (CancelEntryReached.success h.bank h.time).mp ok
    have gate := (CancelChooseAuth.handoff h.bank h.time h.order).mp ⟨t,u,tail,got⟩
    obtain ⟨svc,other⟩ := h.lookup b t u tail got
    exact ⟨b,gate,(CancelChooseSlot.decision h.bank got mode (CancelChooseAuth.space got h.room)
      svc (h.suffix b gate) other).mp ⟨_,ok⟩⟩
  · rintro ⟨b,gate,rule⟩
    obtain ⟨t,u,tail,got⟩ := (CancelChooseAuth.handoff h.bank h.time h.order).mpr gate
    obtain ⟨svc,other⟩ := h.lookup b t u tail got
    exact (CancelChooseSlot.decision h.bank got mode (CancelChooseAuth.space got h.room)
      svc (h.suffix b gate) other).mpr rule

theorem complete (ok : CancelEntry.run corrected p height s = .ok () post) :
    ∃ packed i ctx, Gate s p len height xs e rt packed ∧ Chosen s p xs e i ∧
      Required s p len i xs e (supplyFn i) corrected packed ∧
      Receipt s post p len ctx i xs e packed (priorKeys s p len i xs e (supplyFn i) corrected packed) := by
  obtain ⟨b,t,u,tail,got,_⟩ := (CancelEntryReached.success h.bank h.time).mp ok
  have gate := (CancelChooseAuth.handoff h.bank h.time h.order).mp ⟨t,u,tail,got⟩
  obtain ⟨svc,other⟩ := h.lookup b t u tail got
  obtain ⟨i,v,chosen,_,rule,receipt⟩ := CancelChooseSlot.complete h.bank got mode
    (CancelChooseAuth.space got h.room) svc (h.suffix b gate) other ok
  exact ⟨b,i,base v,gate,chosen,rule,receipt⟩

theorem refused :
    (∃ code v, CancelEntry.run corrected p height s = .err code v ∧
      OwnerReceipt.visible s (CancelEntry.run corrected p height s) = s) ↔
    ¬Allows s p len height xs e rt supplyFn corrected := by
  rw [← decision h mode]
  refine ⟨?_,BankShape.rollback⟩
  rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
  rw [err] at ok
  contradiction

end Program.CancelChooseSigned
