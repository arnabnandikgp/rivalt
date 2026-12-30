import BankActiveComplete
import BankQuiet

namespace Program.BankActiveQuiet
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankTrace OwnerEvents BankAdminCheck
variable {s t : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}

/-! Preserve the attempted trace on both branches of address lookups
and every subsequent check, before any transaction rollback. -/
theorem search (buf n pid out bump : Ptr) : Silent (tryFindProgramAddress buf n pid out bump) := by
  intro s
  unfold tryFindProgramAddress sysTryFindProgramAddress
  split
  · rfl
  split
  · rfl
  split
  · rfl
  dsimp only [tryFindPdaDecoded]
  cases tryFindPda _ _ with
  | none => rfl
  | some pair =>
    obtain ⟨digest,b⟩ := pair
    unfold applyPdaResult
    split
    · rfl
    split
    · rfl
    exact OwnerEvents.bytes ..

theorem shard (m a pid : Ptr) : Silent (Activate.counter m a pid) := by
  unfold Activate.counter
  apply BankTrace.bind (header _ _ _ _ _)
  intro
  iterate 3
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 6
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (search _ _ _ _ _)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  exact fun _ _ => rfl

theorem market (d m st pid status : Ptr) : Silent (Observe.market d m st pid status) := by
  rw [ObserveMarket.parts]
  apply BankTrace.bind
  · unfold Create.marketRecord
    apply BankTrace.bind (header _ _ _ _ _)
    intro
    iterate 5
      apply BankTrace.bind (fun _ => rfl)
      intro
    exact address _ _ _ _ _
  intro
  apply BankTrace.bind
  · unfold ObserveMarket.readPair
    apply BankTrace.bind (BankTrace.key _ _ _)
    intro
    apply BankTrace.bind (header _ _ _ _ _)
    exact fun _ => BankTrace.key _ _ _
  intro
  unfold ObserveMarket.stateKey
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact address _ _ _ _ _

theorem insurance (m a pid : Ptr) : Silent (Activate.insurance m a pid) := by
  unfold Activate.insurance
  apply BankTrace.bind (header _ _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (address _ _ _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => require _ _

theorem lane (m a pid : Ptr) (budget : Bool) : Silent (Activate.lane m a pid budget) := by
  rw [ActivateLane.parts]
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind
  · cases budget <;> simp only [ActivateLane.inspect,Bool.false_eq_true,ite_false,ite_true] <;>
      apply BankTrace.bind (header _ _ _ _ _) <;> exact fun _ _ => rfl
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind
  · unfold ActivateLaneKey.lookup
    iterate 5
      apply BankTrace.bind (fun _ => rfl)
      intro
    exact address _ _ _ _ _
  intro
  cases budget <;> simp only [ActivateLane.limit,Bool.false_eq_true,ite_false,ite_true]
  · apply BankTrace.bind (fun _ => rfl)
    exact fun _ => require _ _
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact require _ _

theorem layout (p pid : Ptr) : Silent (Register.layout p pid) := by
  unfold Register.layout
  apply BankTrace.bind (header _ _ _ _ _)
  intro
  iterate 6
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact address _ _ _ _ _

end Program.BankActiveQuiet
