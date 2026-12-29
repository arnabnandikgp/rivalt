import BankObservationMark

namespace Program.BankObservationOutcome
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable BankAuthority BankActivationClock BankActivationResult
variable {s t u v : SvmState} {p q len mp sp ap feed clock code : Ptr}
    {xs : List SerializedAccSpec} {e : Env} {lookup : Derive} {keys : Nat → Key}
    {c : RiskWire.Clock} {m st a b f d : Raw}
open BankObservationPrice
open BankObservationTime
open BankObservationResult OwnerEvents
open ObserveMarkRoute BankObservationBank BankObservationRuntime

theorem first {check run : SolanaM Unit} {result : Option Ptr}
    (ok : check s = .ok () t) (test : outcome (run t) = result) :
    outcome ((check >>= fun _ => run) s) = result := by
  simp only [Bind.bind,SolanaM.bind,ok]
  exact test

theorem last {run save : SolanaM Unit} {result : Option Ptr}
    (test : outcome (run s) = result)
    (always : ∀ t, run s = .ok () t → ∃ u, save t = .ok () u) :
    outcome ((do run; save; return () : SolanaM Unit) s) = result := by
  simp only [Bind.bind,SolanaM.bind]
  cases step : run s with
  | err => rw [step] at test;exact test
  | ok x t =>
    cases x
    obtain ⟨_,done⟩ := always t step
    rw [step] at test
    simp only [done]
    exact test

theorem plain (bank : Plain s p xs len e lookup)
    (admit : ObserveAccess.Readable e (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3) 1)
    (trusted : ObserveFeed.Trusted lookup (row s p xs 1) (row s p xs 4)) :
    outcome (Observe.entry p s) = expected e.clock (row s p xs 1) (row s p xs 2) (row s p xs 3)
      (row s p xs 4) := by
  have link := BankObservationBank.plain bank
  obtain ⟨t,ok⟩ := (ObserveAccess.readable link.read 1).iff.mpr admit
  rw [five link.serialized link.wide link.count link.bytes]
  exact first (check := auth (slots p xs 4 len) 1) (run := refresh (slots p xs 4 len) (ptr s)) ok
    (BankObservationMark.classification (link.source t ok) trusted (sameId admit))

theorem funded (h : Runtime s p xs len e keys lookup) (bank : Funded s p xs len e lookup)
    (admit : ObserveAccess.Readable e (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3) 2)
    (valid : Observation.funding e (row s p xs 1) (row s p xs 4) ∧ (row s p xs 4).account.writable = true)
    (trusted : ObserveFeed.Trusted lookup (row s p xs 1) (row s p xs 5)) :
    outcome (Observe.entry p s) = expected e.clock (row s p xs 1) (row s p xs 2) (row s p xs 3)
      (row s p xs 5) := by
  let x := slots p xs 5 len
  have link := BankObservationBank.funded bank
  obtain ⟨t,ok⟩ := (ObserveAccess.readable link.read 2).iff.mpr admit
  obtain ⟨u,cfg⟩ := (ObserveFundRead.checked (link.funding t ok)).iff.mpr valid
  have result := BankObservationMark.classification (link.source t u ok cfg) trusted (sameId admit)
  rw [six link.serialized link.wide link.count link.bytes]
  have endStep := last (run := refresh x (ptr s)) (save := retain x (ptr s)) (s := u) result
    (fun _ => BankObservationRetention.afterPublish h bank.count bank.tag ok cfg)
  exact first (check := auth x 2) (run := do fund x; refresh x (ptr s); retain x (ptr s); return ()) ok
    (first (check := fund x) (run := do refresh x (ptr s); retain x (ptr s); return ()) cfg endStep)

end Program.BankObservationOutcome
