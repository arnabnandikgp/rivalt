import BankTermsWriters

namespace Program.BankTermsReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankSignedTerms BankWire BankAuthority
variable {n : Ptr} {ix : Bytes} {e : Env} {xs : List SerializedAccSpec} {keys : Nat → Key}
    {lookup : Derive} {before after : Raw}

def index (xs : List SerializedAccSpec) : Nat := if xs.length = 8 then 6 else 3

def Services (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  if xs.length = 8 then BankSampleRuntime.Sampler s p xs len e keys
  else BankFundRuntime.Finalizer s p xs len e keys

theorem refresh (h : Terms ix n (row s p xs 4))
    (runtime : BankObservationRuntime.Runtime s p xs len e keys lookup)
    (count : xs.length = 6) :
    BankObservationReceipt.Receipt s p xs len e keys lookup (Observe.entry p s) ∧
    Terms ix n (row (OwnerReceipt.visible s (Observe.entry p s)) p xs 4) := by
  refine ⟨BankObservationReceipt.receipt runtime ⟨by omega,by omega⟩,?_⟩
  cases op : Observe.entry p s with
  | err => exact h
  | ok v t =>
    cases v
    exact BankTermsWriters.refresh h runtime count op

theorem funding (h : Terms ix n (row s p xs (index xs)))
    (services : Services s p xs len e keys) :
    BankFunding.Receipt s p xs len e keys (Fund.entry p s) ∧
    Terms ix n (row (OwnerReceipt.visible s (Fund.entry p s)) p xs (index xs)) := by
  unfold Services at services
  unfold index at h ⊢
  have runtime : BankFunding.Runtime s p xs len e keys := by
    unfold BankFunding.Runtime
    split <;> rename_i route
    · rw [ite_eq_left route] at h services
      exact ⟨services,fun _ _ _ => h.cap⟩
    · rw [ite_eq_right route] at h services
      exact ⟨services,fun _ _ => h.cap⟩
  refine ⟨BankFunding.receipt runtime,?_⟩
  cases op : Fund.entry p s with
  | err => exact h
  | ok v t =>
    cases v
    split <;> rename_i route
    · rw [ite_eq_left route] at h services
      exact BankTermsWriters.sample h services route op
    · rw [ite_eq_right route] at h services
      exact BankTermsWriters.finalize h services route op

end Program.BankTermsReceipt
