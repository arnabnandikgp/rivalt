import BankSamplePair

namespace Program.BankFunding
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundSampleAdmission FundSampleRoute
open GovernInput GovernLookup BankObserved BankOriginal OwnerScratch GovernCheck
variable {s t u v : SvmState} {p q len pid mp fp xp : Ptr} {xs ys : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {post : Raw} {log : Bytes}
open BankSampleForm
open BankSampleRuntime
open BankSampleLink
open BankSampleDecision BankTrace BankAdminAttempt
open FundSampleData FundSampleHost FundingWire
variable {x : Raw} {ix : Bytes} {now seq : UInt64} {price : Epoch.Quotient} {y : Int × Nat}
open BankSampleProgress
open BankSampleHistory
variable {e' : Env} {keys' : Nat → Key} {size : Ptr}

/- The account count selects exactly one route. Require only the
services and the initialized cap for the selected route. -/
def Runtime (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  if xs.length = 8 then Sampler s p xs len e keys ∧ Configured s p xs len
  else BankFundRuntime.Finalizer s p xs len e keys ∧ BankFundRuntime.Configured s p xs len

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  if xs.length = 8 then BankSampleDecision.Request s p xs len e keys
  else BankFinalDecision.Request s p xs len e keys

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (step : SvmStep Unit) :=
  if xs.length = 8 then BankSampleReceipt.Receipt s p xs len e keys step
  else BankFinalReceipt.Receipt s p xs len e keys step

variable (h : Runtime s p xs len e keys)
include h

theorem decision : (∃ t, Fund.entry p s = .ok () t) ↔ Request s p xs len e keys := by
  unfold Runtime at h
  unfold Request
  split <;> rename_i count
  · rw [ite_eq_left count] at h
    exact BankSampleDecision.iff_request h.1 h.2 count
  rw [ite_eq_right count] at h
  exact BankFinalDecision.iff_request h.1 h.2 count

theorem receipt : Receipt s p xs len e keys (Fund.entry p s) := by
  unfold Runtime at h
  unfold Receipt
  split <;> rename_i count
  · rw [ite_eq_left count] at h
    exact BankSampleReceipt.receipt h.1 h.2 count
  rw [ite_eq_right count] at h
  exact BankFinalReceipt.receipt h.1 h.2 count

theorem duplicate {i j : Nat} (a : i < j) (b : j < xs.length) (same : keys i = keys j) :
    ∃ code scratch, Fund.entry p s = .err code scratch ∧ traceOf scratch = traceOf s ∧
      OwnerReceipt.visible s (Fund.entry p s) = s := by
  have disallowed : ¬ Request s p xs len e keys := by
    intro request
    unfold Request at request
    split at request <;> exact request.2.1 j b i a same
  obtain ⟨code,scratch,failure,rolled⟩ := BankShape.rollback (fun ok => disallowed ((decision h).mp ok))
  refine ⟨code,scratch,failure,?_,rolled⟩
  unfold Runtime at h
  split at h <;> rename_i count
  · exact BankSampleReceipt.quiet h.1.serialized count _ _ failure
  exact BankFinalReceipt.quiet h.1 h.2 count _ _ failure

end Program.BankFunding
