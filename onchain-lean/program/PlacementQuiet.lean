import PlacementFormat
import BankFundTrace
import FirmPermitHeader
import BankActiveQuiet

namespace Program.PlacementQuiet
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankTrace (Silent)
open PlacementHeaders

theorem signingRead (domain d pid : Ptr) : Silent (signing domain d pid) := by
  unfold signing
  apply BankTrace.bind (BankAdminCheck.header _ _ _ _ _)
  intro
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankAdminCheck.address _ _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => BankTrace.require _ _

theorem listingRead (domain market state pid : Ptr) : Silent (listing domain market state pid) := by
  unfold listing
  apply BankTrace.bind (BankFundTrace.market _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (BankAdminCheck.header _ _ _ _ _)
  intro
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankAdminCheck.address _ _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => BankTrace.require _ _

theorem snapshotRead (domain market acc pid : Ptr) : Silent (snapshot domain market acc pid) := by
  unfold snapshot
  apply BankTrace.bind (FirmPermitHeader.quiet _ _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (BankTrace.key _ _ _)
    intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  iterate 7
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankAdminCheck.address _ _ _ _ _

theorem layoutRead (domain market acc pid : Ptr) : Silent (layout domain market acc pid) := by
  unfold layout
  apply BankTrace.bind (BankActiveQuiet.layout _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankTrace.require _ _

theorem address (ma pid : Ptr) : Silent (OrderStart.marginKey ma pid) := by
  unfold OrderStart.marginKey
  iterate 6
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.response _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ => BankTrace.key _ _ _

theorem financialRead (d ma r pid : Ptr) : Silent (financial d ma r pid) := by
  unfold financial
  apply BankTrace.bind (FirmPermitHeader.quiet _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  intro
  apply BankTrace.bind (address _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind
  · unfold OrderStart.current
    iterate 3
      apply BankTrace.bind (fun _ => rfl)
      intro
    exact BankTrace.require _ _
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (BankAdminCheck.header _ _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  intro
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankAdminCheck.address _ _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankTrace.require _ _

theorem headers (p len : Ptr) (xs : List SerializedAccSpec) :
    Silent (PlacementRoute.headers p len xs) := by
  unfold PlacementRoute.headers PlacementEntry.fixed
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (BankTrace.signature _ _)
  intro
  apply BankTrace.bind (BankFundTrace.domain _ _)
  intro
  apply BankTrace.bind (signingRead _ _ _)
  intro
  apply BankTrace.bind (listingRead _ _ _ _)
  intro
  apply BankTrace.bind (snapshotRead _ _ _ _)
  intro
  apply BankTrace.bind (layoutRead _ _ _ _)
  intro
  apply BankTrace.bind (financialRead _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.original _ _)
  exact fun _ => BankTrace.writable _ _

end Program.PlacementQuiet
