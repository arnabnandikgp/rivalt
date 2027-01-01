import CancelPackedLookup
import CancelLookupQuiet

namespace Program.CancelPackedLookupSilent
open LeanSVM LeanSVM.Verify
open BankTrace (Silent)

theorem blank (row n : Ptr) : Silent (PackedPick.blank row n) := by
  rw [PackedPick.blank]
  split
  · exact fun _ => rfl
  · apply BankTrace.bind (fun _ => rfl)
    intro
    apply BankTrace.bind (BankTrace.require _ _)
    exact fun _ => blank row (n-1)
termination_by n.toNat
decreasing_by
  have nz : n.toNat ≠ 0 := by intro zero;apply ‹n ≠ 0›;exact UInt64.toNat_inj.mp zero
  change (n-1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le]
  · simp;omega
  · exact UInt64.le_iff_toNat_le.mpr (by simp;omega)

theorem fields (row : Ptr) : Silent (PackedRead.fields row) := by
  unfold PackedRead.fields
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ => CancelLookupQuiet.fields _

theorem identity (page row i : Ptr) : Silent (PackedRead.identity page row i) := by
  unfold PackedRead.identity
  iterate 2
    apply BankTrace.bind (BankTrace.key _ _ _)
    intro
  iterate 3
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankTrace.require _ _

theorem occupied (page row i id : Ptr) (live : Bool) :
    Silent (PackedPick.occupied page row i id live false) := by
  unfold PackedPick.occupied
  apply BankTrace.bind (fields _)
  intro
  apply BankTrace.bind (identity _ _ _)
  intro
  simp only [PackedPick.choose,Bool.false_eq_true,ite_false]
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
    apply BankTrace.bind (BankTrace.require _ _)
    intro
  exact fun _ => rfl

theorem pick (page id : Ptr) : Silent (CancelPick.select page id) := by
  unfold CancelPick.select PackedPick.pick
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  split
  · apply BankTrace.bind (BankTrace.require _ _)
    intro
    apply BankTrace.bind (blank _ _)
    intro
    apply BankTrace.bind (BankTrace.require _ _)
    exact fun _ _ => rfl
  · exact occupied _ _ _ _ _

end Program.CancelPackedLookupSilent
