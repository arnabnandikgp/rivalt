import BankObservationRetention

namespace Program.BankObservationReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m st a code : Ptr} {profile : UInt8} {keys : Nat → Key}
open BankObservationInputs BankObservationFeed BankOriginal
open BankObservationRequired BankObservationDecision
open BankObservationBank BankObservationRoute
open BankObservationRuntime
open BankTrace BankAdminAttempt BankObservationComplete

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (lookup : Derive) (step : SvmStep Unit) :=
  match step with
  | .err _ scratch => ¬ Request s p xs len e keys lookup ∧ traceOf scratch = traceOf s ∧
      OwnerReceipt.visible s step = s
  | .ok _ t => Request s p xs len e keys lookup ∧ BankRefreshPost.Result s t p xs len e lookup

variable (h : Runtime s p xs len e keys lookup) (route : Route xs)
include h route

theorem quiet (err : Observe.entry p s = .err code t) : traceOf t = traceOf s := by
  by_cases form : 8 ≤ len ∧ Selected xs (message s p xs len)
  · obtain ⟨wide,sel⟩ := form
    have bytes := BankWirePair.take (BankLayout.instruction h.serialized.wire h.serialized.low).2.1 8
    rcases sel with ⟨n,tag⟩|⟨n,tag⟩
    · rw [tag] at bytes
      rw [five (valid h.serialized.wire) wide n bytes] at err
      exact BankObservationPublish.plain _ _ (start s) _ _ err
    · rw [tag] at bytes
      rw [six (valid h.serialized.wire) wide n bytes] at err
      exact BankObservationRetention.funded h n tag err
  rw [malformed h.serialized route form] at err
  cases err
  rfl

theorem receipt : Receipt s p xs len e keys lookup (Observe.entry p s) := by
  cases step : Observe.entry p s with
  | err code scratch =>
    refine ⟨?_,quiet h route step,rfl⟩
    intro request
    obtain ⟨_,ok⟩ := (iff_request h route).mpr request
    rw [step] at ok
    contradiction
  | ok result t =>
    cases result
    exact accepted h route step

end Program.BankObservationReceipt
