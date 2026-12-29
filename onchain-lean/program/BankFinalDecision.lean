import BankFundRuntime

namespace Program.BankFinalDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundFinalAdmission FundFinalRoute
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {out : FundingWire.Final} {r : Raw}
open BankFinalize
open BankFinalizeResult
variable {a f x m : Raw} {c : RiskWire.Clock} {requested : Nat}
open GovernInput GovernLookup BankObserved BankOriginal
variable {d mp ap fp xp pid : Ptr}
open OwnerScratch GovernCheck BankFinalForm
open BankFinalBody
open BankFundRuntime

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  Selected xs len (message s p xs len) ∧ BankAlias.Distinct keys xs.length ∧
    Allowed e (rows s p xs) ∧ FundFinalWire.Valid e (message s p xs len) (rows s p xs)

theorem requires (h : Finalizer s p xs 16 e keys) (sel : Selected xs 16 (message s p xs 16))
    (ok : Fund.entry p s = .ok () t) : Body xs (receiver s p xs 16) := by
  rw [FundFinalRoute.route h.serialized.wire sel.1 (BankWire.length ..) sel.2.2
    (BankLayout.instruction h.serialized.wire h.serialized.low).2.1,splitRun] at ok
  obtain ⟨_,admission,_⟩ := ok
  exact required h.serialized (by have := h.room;omega) sel.1 admission

variable (h : Finalizer s p xs len e keys) (cfg : Configured s p xs len) (notSample : xs.length ≠ 8)
include h cfg notSample

theorem accepted (ok : Fund.entry p s = .ok () t) :
    Request s p xs len e keys ∧ BankFinalizeEpoch.Progress s t p xs ∧
      Result s t p xs (FundFinalWire.output e (rows s p xs)) := by
  have sel : Selected xs len (message s p xs len) := by
    apply Classical.byContradiction
    intro no
    rw [malformed h.serialized notSample no] at ok
    contradiction
  have size := sel.2.1
  subst len
  have body := requires h sel ok
  have bank := links h sel body
  have bound := cfg sel body
  have dist := (BankAlias.distinct h.canonical).mp (BankFinalBody.distinct sel.1 body)
  obtain ⟨post,host,result⟩ := BankFinalizeResult.committed bank bound ok
  obtain ⟨terms,valid,rfl⟩ := (FundFinalWire.host sel.2.2 (BankWire.length ..) e (rows s p xs)
    bound post).mp host
  exact ⟨⟨sel,dist,terms,valid⟩,BankFinalizeEpoch.progress bank bound ok,result⟩

theorem iff_request : (∃ t, Fund.entry p s = .ok () t) ↔ Request s p xs len e keys := by
  constructor
  · exact fun ⟨_,ok⟩ => (accepted h cfg notSample ok).1
  · rintro ⟨sel,dist,terms,valid⟩
    have size := sel.2.1
    subst len
    have body := BankFinalBody.allowed h.id ((BankAlias.distinct h.canonical).mpr dist) sel.1 terms
    have bound := cfg sel body
    exact (BankFinalizeResult.decision (links h sel body) bound).mpr
      ⟨_,(FundFinalWire.host sel.2.2 (BankWire.length ..) e (rows s p xs)
        bound _).mpr ⟨terms,valid,rfl⟩⟩

theorem rollback (no : ¬ Request s p xs len e keys) :
    ∃ code post, Fund.entry p s = .err code post ∧ OwnerReceipt.visible s (Fund.entry p s) = s :=
  BankShape.rollback (fun ok => no ((iff_request h cfg notSample).mp ok))

end Program.BankFinalDecision
