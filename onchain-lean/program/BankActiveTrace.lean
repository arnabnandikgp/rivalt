import BankActiveQuiet

namespace Program.BankActiveTrace
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankTrace OwnerEvents BankAdminCheck
variable {s t : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
open BankActiveQuiet

theorem ordinary (a rev : Ptr) : Silent (Activate.ordinary a rev) := by
  unfold Activate.ordinary
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 3
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankQuiet.clock _)
  intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 4
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
    apply BankTrace.bind (require _ _)
    intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 4
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact require _ _

theorem transition (st a rev : Ptr) : Silent (Activate.transition st a rev) := by
  unfold Activate.transition
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (ordinary _ _)
  intro
  apply BankTrace.bind (BankQuiet.bump _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankQuiet.bump _ _

theorem check (x : ActivateAdmission.Slots) : Silent (ActivateAdmission.check x) := by
  unfold ActivateAdmission.check
  apply BankTrace.bind
  · unfold ActivateAdmission.authorize
    apply BankTrace.bind
    · unfold ActivateAdmission.admin ObserveAccess.authorize
      apply BankTrace.bind (authority _ _ _ _)
      exact fun _ => BankActiveQuiet.market _ _ _ _ _
    intro
    apply BankTrace.bind (writable _ _)
    exact fun _ => BankAdminQuiet.risk _ _ _ _
  intro
  apply BankTrace.bind
  · unfold ActivateAdmission.assets
    apply BankTrace.bind (insurance _ _ _)
    intro
    iterate 2
      apply BankTrace.bind (lane _ _ _ _)
      intro
    unfold ActivateAdmission.layout ActivateReserves.check
    apply BankTrace.bind (layout _ _)
    intro
    apply BankTrace.bind (BankTrace.key _ _ _)
    intro
    iterate 2
      apply BankTrace.bind (fun _ => rfl)
      intro
    exact require _ _
  intro
  unfold ActivateAdmission.counters ActivateCounters.check
  iterate 4
    apply BankTrace.bind (shard _ _ _)
    intro
  exact require _ _

theorem tail (x : ActivateAdmission.Slots) (n next : Ptr) : Silent (ActivateRoute.tailRun x n next) := by
  unfold ActivateRoute.tailRun
  split
  · apply BankTrace.bind (original _ _)
    exact fun _ _ => rfl
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  unfold ActivateRoute.execute
  apply BankTrace.bind (check _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => transition _ _ _

theorem trace (wire : ValidSerializedInput s p xs len) :
    observed (Activate.entry p s) = traceOf s := by
  by_cases many : 14 ≤ xs.length
  · rw [ActivateRoute.walked wire many]
    have front : Silent (ActivateRoute.markers (ActivateRoute.slots p xs len)) := by
      unfold ActivateRoute.markers
      iterate 3
        apply BankTrace.bind (original _ _)
        intro
      exact original _ _
    exact BankTrace.bind front (fun _ => tail _ _ _) s
  have short : ¬UInt64.ofNat xs.length ≥ 14 := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
    exact many
  simp only [Activate.entry,Bind.bind,SolanaM.bind,ActivateRoute.count wire,SolanaM.require,
    short,decide_false,Bool.false_eq_true,ite_false,SolanaM.fail]
  rfl

theorem refused (wire : ValidSerializedInput s p xs len) (err : Activate.entry p s = .err code t) :
    traceOf t = traceOf s ∧ OwnerReceipt.visible s (Activate.entry p s) = s := by
  have eq := trace wire
  rw [err] at eq ⊢
  exact ⟨eq,rfl⟩

end Program.BankActiveTrace
