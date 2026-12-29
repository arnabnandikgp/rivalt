import BankFinalDecision

namespace Program.BankWideTrace
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankTrace BankAdminAttempt
variable {s t u v : SvmState} {p q d mp ap fp xp pid : Ptr}

/-! The same arithmetic is used on the sample and finalization paths.
It never logs, even if a checked division fails. -/
theorem absolute (dst src : Ptr) : Silent (Wide.abs dst src) := by
  unfold Wide.abs
  apply BankTrace.bind (fun _ => rfl)
  intro sign
  split <;> exact fun _ => rfl

theorem optional {f : SolanaM Unit} {k : Unit → SolanaM Unit} {cond : Prop} [Decidable cond]
    (first : Silent f) (rest : ∀ v, Silent (k v)) :
    Silent (if cond then f >>= k else k ()) := by
  split
  · exact BankTrace.bind first rest
  · exact rest ()

theorem digit (q r a d bit : Ptr) : Silent (Wide.step q r a d bit) := by
  unfold Wide.step
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply optional (fun _ => rfl)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
    apply optional (fun _ => rfl)
    intro
  exact fun _ => rfl

theorem octet (q r a d b : Ptr) : Silent (Wide.octet q r a d b) := by
  unfold Wide.octet
  iterate 7
    apply BankTrace.bind (digit _ _ _ _ _)
    intro
  exact digit _ _ _ _ _

theorem divide (q r a b d : Ptr) (negative : Bool) : Silent (Wide.divide q r a b d negative) := by
  unfold Wide.divide
  iterate 3
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  iterate 9
    apply BankTrace.bind (fun _ => rfl)
    intro
    apply BankTrace.bind (octet _ _ _ _ _)
    intro
  split <;> exact fun _ => rfl

end Program.BankWideTrace
