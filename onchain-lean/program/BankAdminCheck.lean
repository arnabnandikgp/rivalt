import BankMarketRead
import BankQuiet

namespace Program.BankAdminCheck
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTrace OwnerEvents

/-! The trace is observed before the runtime projects a failed
instruction back to the initial bank. Address failure is included. -/
theorem header (q pid n tag code : Ptr) : Silent (Govern.record q pid n tag code) := by
  unfold Govern.record
  apply BankTrace.bind (original _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
    apply BankTrace.bind (require _ _)
    intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => require _ _

theorem address (q pid buf count out : Ptr) : Silent (Govern.checkAddress q pid buf count out) := by
  unfold Govern.checkAddress
  apply BankTrace.bind (response _ _ _ _)
  intro
  apply BankTrace.bind (require _ _)
  exact fun _ => BankTrace.key _ _ _

theorem authority (g cfg dom pid : Ptr) : Silent (Govern.authority g cfg dom pid) := by
  rw [GovernRoot.parts]
  apply BankTrace.bind
  · unfold GovernRoot.start
    apply BankTrace.bind (original _ _)
    intro
    apply BankTrace.bind (signature _ _)
    exact fun _ => header _ _ _ _ _
  intro
  apply BankTrace.bind
  · unfold GovernLookup.protocolKey
    iterate 4
      apply BankTrace.bind (fun _ => rfl)
      intro
    exact address _ _ _ _ _
  intro
  apply BankTrace.bind
  · unfold GovernRoot.next
    apply BankTrace.bind (BankTrace.key _ _ _)
    exact fun _ => header _ _ _ _ _
  intro
  unfold GovernLookup.domainKey
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact address _ _ _ _ _

theorem owned (d acc pid n tag code : Ptr) : Silent (GovernMarket.head d acc pid n tag code) := by
  unfold GovernMarket.head
  apply BankTrace.bind (header _ _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  exact fun _ => BankTrace.key _ _ _

theorem market (d m st pid code : Ptr) : Silent (Govern.marketState d m st pid code) := by
  rw [GovernMarket.parts]
  apply BankTrace.bind (owned _ _ _ _ _ _)
  intro
  unfold GovernMarket.rest
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (address _ _ _ _ _)
  intro
  apply BankTrace.bind (owned _ _ _ _ _ _)
  intro
  unfold GovernMarket.stateKey
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact address _ _ _ _ _

end Program.BankAdminCheck
