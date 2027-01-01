import CancelIsolatedResult
import LaneEndReads
import BankActiveQuiet

namespace Program.CancelIsolatedQuiet
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankActiveProbe (ReadOnly)
open BankTrace (Silent)
open LaneEndReads (cmp)

theorem silent {α : Type} {op : SolanaM α} (read : ReadOnly op) : Silent op := by
  intro s
  have same := read s
  cases call : op s with
  | ok _ t => rw [call] at same;rw [show t = s from same];rfl
  | err _ t => rw [call] at same;rw [show t = s from same];rfl

theorem smaller {n : Ptr} (nz : n ≠ 0) : (measure UInt64.toNat).rel (n-1) n := by
  have pos : 0 < n.toNat := by rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_zero] at nz;omega
  change (n-1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le n 1 (UInt64.le_iff_toNat_le.mpr pos),UInt64.toNat_one]
  omega

theorem skip (q n : Ptr) : ReadOnly (Input.skipAccounts q n) := by
  induction n using WellFounded.induction (measure UInt64.toNat).wf generalizing q with
  | h n ih =>
    rw [Input.skipAccounts]
    split
    · exact fun _ => rfl
    · next nz => exact BankActiveProbe.bind (BankActiveProbe.cursor _) (ih _ (smaller nz))

theorem addr (q : Ptr) : ReadOnly (inputAddr q 88) := by
  unfold inputAddr
  exact BankActiveProbe.bind (BankActiveProbe.check _ _) fun _ =>
    BankActiveProbe.bind (BankActiveProbe.check _ _) fun _ _ => rfl

theorem seek (q target n : Ptr) : ReadOnly (Collect.seek q target n) := by
  induction n using WellFounded.induction (measure UInt64.toNat).wf generalizing q with
  | h n ih =>
    rw [Collect.seek]
    split
    · exact fun _ => rfl
    · next nz =>
      apply BankActiveProbe.bind (addr _)
      intro a
      apply BankActiveProbe.bind (fun _ => rfl)
      intro flag
      have go : ReadOnly (AccountView.nextPassed a >>= fun b => Collect.seek b target (n-1)) := by
        rw [AccountView.nextPassed_bind]
        exact BankActiveProbe.bind (BankActiveProbe.bind (addr _) BankActiveProbe.cursor)
          (ih _ (smaller nz))
      split
      · apply BankActiveProbe.bind (cmp _ _)
        intro yes
        split
        · exact fun _ => rfl
        · exact go
      · exact go

theorem header (a pid : Ptr) : ReadOnly (CancelIsolated.header a pid) :=
  BankActiveProbe.bind (LaneEndReads.writable _ _) (fun _ => LaneEndReads.header _ _ _ _)

theorem identity (m l a : Ptr) : ReadOnly (CancelIsolated.identity m l a) := by
  unfold CancelIsolated.identity
  apply BankActiveProbe.bind (cmp _ _)
  intro
  iterate 4
    apply BankActiveProbe.bind (fun _ => rfl)
    intro
  exact BankActiveProbe.check _ _

theorem derive (pid m ip key : Ptr) : Silent (PlacementAddresses.isolated pid m ip key) := by
  unfold PlacementAddresses.isolated
  iterate 6
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankActiveQuiet.search _ _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ => BankTrace.key _ _ _

theorem check (a m r l pid : Ptr) : Silent (CancelIsolated.check a m r l pid) := by
  unfold CancelIsolated.check
  apply BankTrace.bind (silent (header _ _))
  intro
  apply BankTrace.bind (silent (identity _ _ _))
  intro
  apply BankTrace.bind (derive _ _ _ _)
  intro
  unfold CancelIsolated.orders
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankTrace.require _ _

theorem quiet (first n m r l pid : Ptr) : Silent (CancelIsolated.load first n m r l pid) := by
  unfold CancelIsolated.load
  apply BankTrace.bind
  · unfold CancelIsolated.index
    apply BankTrace.bind (silent (seek _ _ _))
    intro
    apply BankTrace.bind (BankTrace.require _ _)
    exact fun _ _ => rfl
  intro
  apply BankTrace.bind (silent (skip _ _))
  intro
  apply BankTrace.bind (check _ _ _ _ _)
  exact fun _ _ => rfl

end Program.CancelIsolatedQuiet
