import CrossDeficitAliases
import PlacementQuiet
import CancelIsolatedQuiet
import LaneEndSeen

namespace Program.CrossDeficitQuiet
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open BankTrace (Silent)
open CancelIsolatedQuiet (silent smaller)

theorem record (a pid n tag : Ptr) : Silent (MarketReserves.record a pid n tag) := by
  unfold MarketReserves.record Owner.check
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => BankTrace.require _ _

theorem headers (d ma session pid : Ptr) : Silent (CrossDeficitAccounts.headers d ma session pid) := by
  unfold CrossDeficitAccounts.headers Owner.check
  iterate 2
    apply BankTrace.bind (BankTrace.original _ _)
    intro
  iterate 2
    apply BankTrace.bind (record _ _ _ _)
    intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (record _ _ _ _)
  intro
  iterate 3
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  exact fun _ => BankTrace.writable _ _

theorem margin (d ma pid : Ptr) : Silent (CrossDeficitAccounts.margin d ma pid) := by
  unfold CrossDeficitAccounts.margin
  apply BankTrace.bind (PlacementQuiet.address _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankTrace.require _ _

theorem sessionKey (ma session pid : Ptr) : Silent (CrossDeficitAccounts.sessionKey ma session pid) := by
  unfold CrossDeficitAccounts.sessionKey
  iterate 7
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.response _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ => BankTrace.key _ _ _

theorem session (d ma acct pid : Ptr) : Silent (CrossDeficitAccounts.session d ma acct pid) := by
  unfold CrossDeficitAccounts.session
  apply BankTrace.bind (sessionKey _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (BankTrace.key _ _ _)
    intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (silent (LaneEndSeen.address _ _))
  intro
  iterate 3
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankTrace.require _ _

theorem remaining (p n seen : Ptr) : Silent (CrossDeficitAccounts.checkRows p n seen) := by
  induction n using WellFounded.induction (measure UInt64.toNat).wf generalizing p seen with
  | h n ih =>
    rw [CrossDeficitAccounts.checkRows]
    split
    · exact fun _ => rfl
    next nz =>
      apply BankTrace.bind (fun _ => rfl)
      intro
      iterate 2
        apply BankTrace.bind (BankTrace.require _ _)
        intro
      apply BankTrace.bind (silent (BankActiveProbe.cursor _))
      exact fun _ => ih _ (smaller nz) _ _

theorem reserve (p n a : Ptr) : Silent (CrossDeficitPortfolio.reserved p n a) := by
  induction n using WellFounded.induction (measure UInt64.toNat).wf generalizing p a with
  | h n ih =>
    rw [CrossDeficitPortfolio.reserved]
    split
    · exact fun _ => rfl
    next nz =>
      apply BankTrace.bind (fun _ => rfl)
      intro
      apply BankTrace.bind (BankTrace.require _ _)
      exact fun _ => ih _ (smaller nz) _ _

theorem audit (q : CrossDeficitWire.Slots) (n : Ptr) : Silent (CrossDeficitAdmission.audit q n) := by
  unfold CrossDeficitAdmission.audit CrossDeficitValidate.validate CrossDeficitAccounts.validate
    CrossDeficitAccounts.checkStep CrossDeficitPortfolio.obligations CrossDeficitAccounts.remaining
  simp only [GovernRole.assoc]
  apply BankTrace.bind (headers _ _ _ _)
  intro
  apply BankTrace.bind (ProducerDomain.quiet _ _)
  intro
  apply BankTrace.bind (margin _ _ _)
  intro
  apply BankTrace.bind (session _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (remaining _ _ _)
  intro
  iterate 4
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (reserve _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ _ => rfl

end Program.CrossDeficitQuiet
