import CancelDistinctEntry

namespace Program.CancelDistinctSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelGateInput (rows)
open MakerClock (stamp)
open CancelEntryReached (Reached)
open CancelIsolatedSelection (Chosen)
open CancelRenewSigned (Required priorKeys)
open CancelSealFull (Receipt)
open CancelChooseSlot (Services)
open CancelChooseAuth (Gate)
variable {s t u post : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env} {keys : Nat → Key} {corrected packed : Bool}
variable {rt : StartRule.Runtime} {supplyFn : Ptr → RiskWire.Keys}
open CancelIsolatedIndex (Original)
open CancelDistinctWindow (Passive)

/-- The bank supplies canonical key identities and marks deployed data
accounts non-executable. A repeated account is a legitimate input.
Only lookups beyond the duplicate check need the full suffix model. -/
structure Runtime (s : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) (keys : Nat → Key)
    (supplyFn : Ptr → RiskWire.Keys) (corrected : Bool) : Prop where
  bank : CancelGateRaw.Runtime s p xs len e
  time : PlacementBankClock.Runtime s e
  room : 2408 ≤ s.stackSp.toNat
  order : CancelChooseAuth.Service s p len height xs e rt
  suffix : ∀ packed, Gate s p len height xs e rt packed → BankAlias.Canonical xs keys ∧ Passive xs
  lookup : ∀ packed t u tail, Reached s t u p len height tail xs e packed →
    CancelIsolatedBank.Service s (stamp u) p len xs e ∧
    (Original xs → Services s u p len xs e supplyFn corrected packed)

variable (h : Runtime s p len height xs e rt keys supplyFn corrected)
include h

theorem unique (valid : Original xs) :
    CancelChooseSigned.Runtime s p len height xs e rt keys supplyFn corrected := by
  refine ⟨h.bank,h.time,h.room,h.order,?_,?_⟩
  · intro b gate
    obtain ⟨canonical,pass⟩ := h.suffix b gate
    exact ⟨canonical,valid,fun j ge lt => pass j ge lt (valid j ge lt)⟩
  · intro b t u tail got
    obtain ⟨svc,other⟩ := h.lookup b t u tail got
    exact ⟨svc,other valid⟩

variable (mode : byte (rows s p xs).ma 78 = 0)
include mode

theorem original (ok : CancelEntry.run corrected p height s = .ok () post) :
    Original xs := by
  obtain ⟨b,t,u,tail,got,_⟩ := (CancelEntryReached.success h.bank h.time).mp ok
  have gate := (CancelChooseAuth.handoff h.bank h.time h.order).mp ⟨t,u,tail,got⟩
  exact CancelDistinctEntry.original h.bank got mode (CancelChooseAuth.space got h.room)
    (h.lookup b t u tail got).1 (h.suffix b gate).2 ok

theorem decision :
    (∃ post, CancelEntry.run corrected p height s = .ok () post) ↔
      Original xs ∧ CancelChooseSigned.Allows s p len height xs e rt supplyFn corrected := by
  constructor
  · rintro ⟨post,ok⟩
    have valid := original h mode ok
    exact ⟨valid,(CancelChooseSigned.decision (unique h valid) mode).mp ⟨_,ok⟩⟩
  · rintro ⟨valid,allow⟩
    exact (CancelChooseSigned.decision (unique h valid) mode).mpr allow

theorem complete (ok : CancelEntry.run corrected p height s = .ok () post) :
    Original xs ∧ ∃ packed i ctx, Gate s p len height xs e rt packed ∧ Chosen s p xs e i ∧
      Required s p len i xs e (supplyFn i) corrected packed ∧
      Receipt s post p len ctx i xs e packed (priorKeys s p len i xs e (supplyFn i) corrected packed) := by
  have valid := original h mode ok
  exact ⟨valid,CancelChooseSigned.complete (unique h valid) mode ok⟩

end Program.CancelDistinctSigned
