import CancelDispatchRoute

namespace Program.CancelDispatchResult
open LeanSVM LeanSVM.Verify Venue Wire OwnerImage OwnerEvents
open GovernInput (Frame)
open CancelShape (Format)
open CancelDispatch (request run)
open CollectSequence (bind refused)
open MakerRoute (num countEq)
variable {s t u : SvmState} {p len height code : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed : Bool}

open CancelDispatchRoute (few invalid selected)

/-- Readiness only for the shared front end. The remaining account count
is bounded. Tail identities, destination, clock and authority have not
been checked, and neither form has modified a financial account. -/
def Ready (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len height : Ptr)
    (e : Governance.Env) (packed : Bool) :=
  Format (BankWire.message s p xs len) packed ∧
    CancelGateResult.Ready s p xs len height e packed

structure Spec (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len height : Ptr)
    (e : Governance.Env) (packed : Bool) : Prop where
  iff : (∃ t, run p height s = .ok packed t) ↔ Ready s p xs len height e packed
  frame : ∀ t, run p height s = .ok packed t → Frame s t 464

theorem quiet (wire : ValidSerializedInput s p xs len) (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (height : Ptr) : observed (run p height s) = traceOf s := by
  by_cases many : 7 ≤ xs.length
  · by_cases yes : ∃ b, Format (BankWire.message s p xs len) b
    · obtain ⟨b,fmt⟩ := yes
      rw [selected wire low many fmt]
      exact BankTrace.bind (CancelGateQuiet.silent p len height xs b) (fun _ _ => rfl) s
    · rw [invalid wire low many (fun b fmt => yes ⟨b,fmt⟩)];rfl
  · rw [few wire (Nat.lt_of_not_ge many)];rfl

variable (h : CancelGateRaw.Runtime s p xs len e)
include h

theorem checked (height : Ptr) (packed : Bool) :
    Spec s p xs len height e packed := by
  have gate := CancelGateResult.checked h height packed
  constructor
  · constructor
    · rintro ⟨t,ok⟩
      obtain ⟨_,fmt,step⟩ := (CancelDispatchRoute.accepted h.bank.wire h.bank.low).mp ok
      exact ⟨fmt,gate.iff.mp ⟨t,step⟩⟩
    · rintro ⟨fmt,ready⟩
      obtain ⟨t,step⟩ := gate.iff.mpr ready
      exact ⟨t,(CancelDispatchRoute.accepted h.bank.wire h.bank.low).mpr ⟨ready.1.1,fmt,step⟩⟩
  · intro t ok
    exact gate.frame t ((CancelDispatchRoute.accepted h.bank.wire h.bank.low).mp ok).2.2

theorem rejected (bad : ∀ b, ¬ Ready s p xs len height e b) :
    ∃ code t, run p height s = .err code t ∧ traceOf t = traceOf s := by
  have trace := quiet h.bank.wire h.bank.low height
  cases op : run p height s with
  | err code t =>
    rw [op] at trace
    exact ⟨code,t,rfl,trace⟩
  | ok b t => exact (bad b ((checked h height b).iff.mp ⟨t,op⟩)).elim

/-- Read the actual signed fields after the fixed-address checks. -/
theorem fields (ok : run p height s = .ok packed t) :
    loadU64 (OwnerPair.message p xs) 8 t = .ok (CancelShape.revision (BankWire.message s p xs len)) t ∧
    (packed = true → loadU64 (OwnerPair.message p xs) 16 t =
      .ok (CancelShape.id (BankWire.message s p xs len)) t) := by
  have spec := checked h height packed
  obtain ⟨high,image,_⟩ := BankLayout.instruction h.bank.wire h.bank.low
  have later := OwnerScratch.keepInput image high (GovernInput.below (spec.frame t ok))
  have fmt := (spec.iff.mp ⟨t,ok⟩).1
  refine ⟨CancelShape.readRevision later fmt,?_⟩
  intro yes
  subst packed
  exact CancelShape.readId later fmt

end Program.CancelDispatchResult
