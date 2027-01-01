import LaneStartLate
import LaneEndQuiet
import BankActiveQuiet

namespace Program.LaneStartQuiet
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open LaneStartRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open LaneStartPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}

open LaneStartFront (Prepared Full)
open LaneStartServices (Services rent)
open LaneStartScope (Scope retained later together)
open LaneStartWire (identities)
variable (h : Services s p len xs env addr) (many : 14 ≤ xs.length)
    (front : Prepared s p xs len env addr)
    (a : openPos p len xs s = .ok mb t) (b : openLane p len xs t = .ok rb u)

open BankTrace (Silent)
open LaneStartLate (auth)
theorem headers (p len : Ptr) (xs : List SerializedAccSpec) : Silent (gate p len xs) := by
  simp only [gate,LaneStart.headers,GovernRole.assoc]
  exact BankTrace.bind (BankTrace.original _ _) fun _ =>
    BankTrace.bind (BankTrace.original _ _) fun _ =>
    BankTrace.bind (BankTrace.signature _ _) fun _ =>
    BankTrace.bind (BankTrace.signature _ _) fun _ =>
    BankTrace.bind (BankTrace.writable _ _) fun _ =>
    BankTrace.bind (FirmPermitHeader.quiet _ _ _ _) fun _ =>
    BankTrace.bind (FirmPermitHeader.quiet _ _ _ _) fun _ =>
    BankTrace.bind (MakerExitGuard.silentHeader _ _ _ _) fun _ =>
    BankTrace.bind (FirmPermitHeader.quiet _ _ _ _) fun _ =>
    BankTrace.bind (MakerExitGuard.silentHeader _ _ _ _) fun _ =>
    BankTrace.bind (BankTrace.original _ _) fun _ =>
    BankTrace.bind (BankTrace.original _ _) fun _ =>
    BankTrace.original _ _

theorem marketStep (p m pid : Ptr) : Silent (LaneStartAccess.marketBinding p m pid) := by
  rw [LaneStartMarket.parts]
  apply BankTrace.bind
  · unfold LaneStartMarket.marketKey
    exact BankTrace.bind (fun _ => rfl) fun _ =>
      BankTrace.bind (fun _ => rfl) fun _ =>
      BankTrace.bind (fun _ => rfl) fun _ =>
      BankTrace.bind (fun _ => rfl) fun _ =>
      BankTrace.bind (fun _ => rfl) fun _ =>
      MakerAddress.quiet _ _ _ _ _
  intro
  unfold LaneStartMarket.fields
  exact BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.require _ _

theorem linked (r c z : Ptr) : Silent (LaneStartAccess.linked r c z) := by
  unfold LaneStartAccess.linked
  exact BankTrace.bind (BankTrace.original _ _) fun _ =>
    BankTrace.bind (BankTrace.original _ _) fun _ =>
    BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.key _ _ _

theorem identity (o r m k c pid : Ptr) : Silent (LaneStartAccess.identities o r m k c pid) := by
  unfold LaneStartAccess.identities
  exact BankTrace.bind (LaneEndQuiet.registration _ _ _ _) fun _ =>
    BankTrace.bind (MakerExitGuard.silentMargin _ _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (marketStep _ _ _) fun _ =>
    BankTrace.bind (LaneEndQuiet.budgetStep _ _ _) fun _ =>
    BankTrace.key _ _ _

theorem header (b pid n tag : Ptr) : Silent (LaneStartAccess.published b pid n tag) := by
  unfold LaneStartAccess.published
  exact BankTrace.bind (BankTrace.original _ _) fun _ =>
    BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.require _ _

theorem boundBook (r k ip b : Ptr) : Silent (LaneStartAccess.bookBinding r k ip b) := by
  unfold LaneStartAccess.bookBinding
  exact BankTrace.bind (header _ _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankActiveQuiet.search _ _ _ _ _) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.key _ _ _

theorem boundPrice (r b a : Ptr) : Silent (LaneStartAccess.priceBinding r b a) := by
  unfold LaneStartAccess.priceBinding
  exact BankTrace.bind (header _ _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankActiveQuiet.search _ _ _ _ _) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.require _ _

theorem publication (p : Ptr) (xs : List SerializedAccSpec) : Silent (check p xs) := by
  unfold LaneStartRoute.check LaneStartPublication.check
  exact BankTrace.bind (boundBook _ _ _ _) fun _ => boundPrice _ _ _

include h many front a b

theorem silent (lookup : LaneStartAfter.Search s u p len xs addr) :
    observed (late p len xs u) = traceOf u := by
  have same : Silent (auth p len xs) :=
    BankTrace.bind (FirmEnrollProtocol.quiet _ _ _) fun _ =>
    BankTrace.bind (linked _ _ _) fun _ => identity _ _ _ _ _ _
  rw [LaneStartLate.parts]
  have early := same u
  cases step : auth p len xs u with
  | err c v =>
    rw [step] at early
    simp only [Bind.bind,SolanaM.bind,step]
    exact early
  | ok x v =>
    cases x
    have fr := (LaneStartLate.roles h many front a b lookup).frame v step
    rw [MakerClock.bind step]
    exact (LaneStartApproval.silent h many front a b fr).trans fr.trace

end Program.LaneStartQuiet
