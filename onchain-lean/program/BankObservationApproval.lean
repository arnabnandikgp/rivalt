import BankObservationQuiet

namespace Program.BankObservationApproval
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

theorem compareKeys (p q : Ptr) : Silent (pubkeyEq p q) := by
  intro s
  unfold pubkeyEq
  simp only [Bind.bind,SolanaM.bind,rawLoadU64]
  split
  · rfl
  simp only [SolanaM.bind,rawLoadU64]
  split
  · rfl
  simp only [SolanaM.bind,rawLoadU64]
  split <;> rfl

theorem approve (m st a feed clock : Ptr) : Silent (Observe.approve m st a feed clock) := by
  unfold Observe.approve
  iterate 6
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 3
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 6
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  split
  · exact fun _ => rfl
  apply BankTrace.bind (compareKeys _ _)
  intro
  split
  · exact require _ _
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact require _ _

end Program.BankObservationApproval
