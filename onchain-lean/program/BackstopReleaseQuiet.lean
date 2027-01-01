import BackstopReleasePrepare
import BankWideTrace
import BankGovReject

namespace Program.BackstopReleaseQuiet
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open Governance (asBytes field)
open LaneEndRule (State settle room)
open LaneEndWitness (Extra)
open BackstopReleaseRule
variable {f : Fixed} {z : Extra} {y : State} {slot : UInt64}
open BankTrace (Silent)
open BackstopReleaseRoute (Slots prepare auth)

theorem coefficient (p : Ptr) : BankTrace.Silent (CancelKeeperRow.coefficient p) := by
  unfold CancelKeeperRow.coefficient
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankTrace.require _ _

theorem quiet (slot size : Ptr) (short : Bool) : BankTrace.Silent (CancelKeeperRow.position slot size short) := by
  unfold CancelKeeperRow.position
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  iterate 2
    apply BankTrace.bind (coefficient _)
    intro
  split
  · iterate 2
      apply BankTrace.bind (fun _ => rfl)
      intro
    exact BankTrace.require _ _
  · iterate 3
      apply BankTrace.bind (fun _ => rfl)
      intro
    iterate 2
      apply BankTrace.bind (BankWideTrace.absolute _ _)
      intro
    iterate 7
      apply BankTrace.bind (fun _ => rfl)
      intro
    exact BankTrace.require _ _


theorem originals (cursor n : Ptr) : Silent (BackstopRelease.originals cursor n) := by
  rw [BackstopRelease.originals]
  split
  · exact fun _ => rfl
  · refine BankTrace.bind (BankGovReject.next _) (fun a =>
      BankTrace.bind (fun _ => rfl) (fun i =>
        BankTrace.bind (BankTrace.require _ _) (fun _ =>
          BankTrace.bind (BankTrace.require _ _) (fun _ => originals a (n-1)))))
termination_by n.toNat
decreasing_by
  rename_i nz
  have hz : n.toNat ≠ 0 := fun e => nz (UInt64.toNat_inj.mp (by rw [e];rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (n - 1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le,one]
  · omega
  · rw [UInt64.le_iff_toNat_le,one];omega

theorem recordSilent (p pid size tag : Ptr) : Silent (BackstopExit.record p pid size tag) := by
  unfold BackstopExit.record Owner.check
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  exact BankTrace.require _ _

theorem header (q : Slots) : Silent (BackstopReleaseRoute.check q) := by
  unfold BackstopReleaseRoute.check BackstopRelease.headers BackstopExit.headers Owner.check
  simp only [GovernRole.assoc]
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (BankTrace.signature _ _)
  intro
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (recordSilent _ _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (recordSilent _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  intro
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (recordSilent _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (recordSilent _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (recordSilent _ _ _ _)
  intro
  exact BankTrace.writable _ _

theorem addressSilent (p a pid l h n : Ptr) : Silent (BackstopExit.address p a pid l h n) := by
  unfold BackstopExit.address
  iterate 7
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.response _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  exact BankTrace.key _ _ _

theorem authority (q : Slots) : Silent (auth q) := by
  unfold auth BackstopRelease.authorize BackstopExit.authorize BackstopExit.margin
    BackstopExit.active BackstopRelease.positionKey BackstopRelease.recordKey
    BackstopRelease.budgetKey BackstopRelease.linked BackstopRelease.membership
  simp only [GovernRole.assoc]
  apply BankTrace.bind (addressSilent _ _ _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 4
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (addressSilent _ _ _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 7
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.response _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.response _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  iterate 7
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.response _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  exact BankTrace.require _ _

theorem clock (c a : Ptr) : Silent (BackstopRelease.clock c a) := by
  unfold BackstopRelease.clock Owner.check BackstopRelease.eligible
  repeat' first
    | exact BankTrace.require _ _
    | exact BankTrace.response _ _ _ _
    | exact BankTrace.key _ _ _
    | exact BankTrace.signature _ _
    | exact BankTrace.writable _ _
    | exact BankTrace.original _ _
    | exact BankQuiet.clock _
    | exact quiet _ _ _
    | (refine BankTrace.bind ?_ ?_)
    | (intro s; rfl)
    | intro _

theorem silent (q : Slots) (n : Ptr) : Silent (prepare q n) :=
  BankTrace.bind (header q) (fun _ =>
    BankTrace.bind (authority q) (fun _ =>
      BankTrace.bind (BankTrace.require _ _) (fun _ =>
        BankTrace.bind (originals q.b n) (fun _ => clock _ _))))


end Program.BackstopReleaseQuiet
