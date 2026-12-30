import BankObservationOutcome

namespace Program.BankObservationCodes
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable BankAuthority BankActivationClock BankActivationResult
variable {s t u v : SvmState} {p q len mp sp ap feed clock code : Ptr}
    {xs : List SerializedAccSpec} {e : Env} {lookup : Derive} {keys : Nat → Key}
    {c : RiskWire.Clock} {m st a b f d : Raw}
open BankObservationPrice
open BankObservationTime
open BankObservationResult OwnerEvents
open ObserveMarkRoute BankObservationBank BankObservationRuntime
open BankObservationRequired

/-! Condition on record admission and a trusted feed. No price, age,
source ordering, confidence limit or counter test is an assumption. -/
def Admitted (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) (lookup : Derive) :=
  let m := row s p xs 1
  let a := row s p xs 3
  let b := row s p xs 4
  let st := row s p xs 2
  let d := row s p xs 0
  (if xs.length = 5 then ObserveAccess.Readable e d m st a 1
    else ObserveAccess.Readable e d m st a 2 ∧
      (Observation.funding e m b ∧ b.account.writable = true)) ∧
    ObserveFeed.Trusted lookup m (row s p xs (xs.length-1))

variable (h : Runtime s p xs len e keys lookup) (sel : Selected xs (message s p xs len))
    (distinct : BankAlias.Distinct keys xs.length) (admit : Admitted s p xs e lookup)
include h sel distinct admit

theorem accounts : Body xs (BankObserved.receiver s p xs len) := by
  have orig := (BankAlias.distinct h.canonical).mpr distinct
  have n : xs.length = 5 ∨ xs.length = 6 := sel.imp And.left And.left
  obtain ⟨inputs,feed⟩ := admit
  have last : BankObservationFeed.Feed xs (xs.length-1) :=
    ⟨orig _ (by omega),BankTable.size.symm.trans feed.1.2.2.2.2.1⟩
  split at inputs
  · exact ⟨BankObservationBody.records h.id orig (by omega) inputs,last,fun _ => by omega⟩
  obtain ⟨read,fund,_⟩ := inputs
  simp only [Observation.funding,Bool.and_eq_true,GovernContract.record_iff,and_assoc] at fund
  exact ⟨BankObservationBody.records h.id orig (by omega) read,last,
    fun _ => BankContractBody.field h.id orig (by omega) fund.1⟩

theorem classification :
    outcome (Observe.entry p s) = expected e.clock (row s p xs 1) (row s p xs 2) (row s p xs 3)
      (row s p xs (xs.length-1)) := by
  rcases links h sel (accounts h sel distinct admit) with small|large
  · simp only [Admitted,small.count,ite_true] at admit
    rw [small.count]
    exact BankObservationOutcome.plain small admit.1 admit.2
  · simp only [Admitted,large.count,show ¬ (6:Nat) = 5 by decide,ite_false] at admit
    rw [large.count]
    exact BankObservationOutcome.funded h large admit.1.1 admit.1.2 admit.2

theorem refused (err : expected e.clock (row s p xs 1) (row s p xs 2) (row s p xs 3)
    (row s p xs (xs.length-1)) = some code) :
    ∃ scratch, Observe.entry p s = .err code scratch ∧ traceOf scratch = traceOf s ∧
      OwnerReceipt.visible s (Observe.entry p s) = s := by
  have eq := (classification h sel distinct admit).trans err
  have count : xs.length = 5 ∨ xs.length = 6 := sel.imp And.left And.left
  cases step : Observe.entry p s with
  | ok => rw [step] at eq;cases eq
  | err n t =>
    rw [step] at eq
    have same : n = code := Option.some.inj eq
    subst n
    exact ⟨t,rfl,BankObservationReceipt.quiet h (by unfold BankObservationRoute.Route;omega) step,rfl⟩

end Program.BankObservationCodes
