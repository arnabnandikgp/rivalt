import OwnerPairSpec

namespace Program.BankTrace
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage


/-! Composing trace preservation includes failed instructions and
address service refusals. This property places no constraint on bytes
written to scratch memory. -/
open OwnerEvents

def Silent {α : Type} (program : SolanaM α) : Prop :=
  ∀ s, observed (program s) = traceOf s

theorem bind {α β : Type} {program : SolanaM α} {f : α → SolanaM β}
    (one : Silent program) (two : ∀ x, Silent (f x)) : Silent (program >>= f) := by
  intro s
  have init := one s
  simp only [Bind.bind,SolanaM.bind]
  cases h : program s with
  | err => rw [h] at init; exact init
  | ok x t =>
    rw [h] at init
    exact (two x t).trans init

theorem require (cond : Bool) (err : UInt64) : Silent (SolanaM.require cond err) := by
  intro s
  cases cond <;> rfl

theorem signature (p code : Ptr) : Silent (requireSigner p code) :=
  bind (program := AccountView.isSigner p) (f := fun b => SolanaM.require b code)
    (fun _ => rfl) (fun ok => require ok code)

theorem original (p code : Ptr) : Silent (requireNonDup p code) :=
  bind (program := rawLoadU8 p) (f := fun b => SolanaM.require (b == ABI.nonDupMarker) code)
    (fun _ => rfl) (fun _ => require _ _)

theorem writable (p code : Ptr) : Silent (requireWritable p code) :=
  bind (program := AccountView.isWritable p) (f := fun b => SolanaM.require b code)
    (fun _ => rfl) (fun ok => require ok code)

theorem key (p q code : Ptr) : Silent (requireKeyEq p q code) := by
  unfold requireKeyEq
  apply bind
  · intro s
    unfold pubkeyEq
    simp only [Bind.bind,SolanaM.bind,rawLoadU64]
    split
    · rfl
    simp only [SolanaM.bind,rawLoadU64]
    split
    · rfl
    simp only [SolanaM.bind,rawLoadU64]
    split <;> rfl
  · exact fun _ => require _ _

theorem response (buf n pid out : Ptr) : Silent (createProgramAddress buf n pid out) := by
  intro s
  unfold createProgramAddress sysCreateProgramAddress
  split
  · rfl
  split
  · rfl
  split
  · rfl
  · dsimp only
    split
    · split
      · rfl
      · exact OwnerEvents.bytes ..
    · rfl

end Program.BankTrace
