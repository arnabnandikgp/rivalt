import BankObservationComplete

namespace Program.BankObservationQuiet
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

theorem inputs (x : Slots) (profile : UInt8) : Silent (auth x profile) := by
  unfold auth Observe.inputs
  apply BankTrace.bind
  · unfold Create.domainRecord
    apply BankTrace.bind (BankAdminCheck.header _ _ _ _ _)
    intro
    iterate 5
      apply BankTrace.bind (fun _ => rfl)
      intro
    exact BankAdminCheck.address _ _ _ _ _
  intro
  apply BankTrace.bind (BankActiveQuiet.market _ _ _ _ _)
  intro
  apply BankTrace.bind (BankAdminQuiet.risk _ _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => require _ _

theorem funding (x : Slots) : Silent (fund x) := by
  unfold fund Observe.funding
  apply BankTrace.bind (BankAdminCheck.header _ _ _ _ _)
  intro
  apply BankTrace.bind (writable _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankAdminCheck.address _ _ _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact require _ _

theorem oracle (mp feed : Ptr) : Silent (Observe.feedAccount mp feed) := by
  unfold Observe.feedAccount
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 7
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankActiveQuiet.search _ _ _ _ _)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact require _ _

end Program.BankObservationQuiet
