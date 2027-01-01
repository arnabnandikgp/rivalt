import CancelWitness
import CancelIsolatedQuiet

namespace Program.CancelWitnessQuiet
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankActiveProbe (ReadOnly)
open CancelIsolatedQuiet (smaller)

theorem scan (q n : Ptr) : ReadOnly (CancelWitness.scan q n) := by
  induction n using WellFounded.induction (measure UInt64.toNat).wf generalizing q with
  | h n ih =>
    rw [CancelWitness.scan]
    split
    · exact fun _ => rfl
    · next nz =>
      apply BankActiveProbe.bind (BankActiveProbe.cursor _)
      intro next
      apply BankActiveProbe.bind (fun _ => rfl)
      intro i
      exact BankActiveProbe.bind (BankActiveProbe.check _ _) (fun _ => ih _ (smaller nz) next)

theorem unique (q n seen : Ptr) : ReadOnly (ReleaseSigned.unique q n seen) := by
  induction n using WellFounded.induction (measure UInt64.toNat).wf generalizing q seen with
  | h n ih =>
    rw [ReleaseSigned.unique]
    split
    · exact fun _ => rfl
    · next nz =>
      apply BankActiveProbe.bind (BankActiveProbe.cursor _)
      intro next
      apply BankActiveProbe.bind (fun _ => rfl)
      intro i
      split
      · exact BankActiveProbe.bind (fun _ => rfl) (ih _ (smaller nz) next)
      · apply BankActiveProbe.bind (BankActiveProbe.check _ _)
        intro
        apply BankActiveProbe.bind (BankActiveProbe.check _ _)
        intro
        exact BankActiveProbe.bind (fun _ => rfl) (ih _ (smaller nz) next)

theorem witnesses (order count : Ptr) : ReadOnly (CancelWitness.witnesses order count) :=
  BankActiveProbe.bind (scan _ _) (fun _ =>
    BankActiveProbe.bind (BankActiveProbe.check _ _) (fun _ => unique _ _ _))

theorem access (height count margin order : Ptr) (packed : Bool) :
    ReadOnly (CancelWitness.access height count margin order packed) := by
  unfold CancelWitness.access
  apply BankActiveProbe.bind (BankActiveProbe.check _ _)
  intro
  apply BankActiveProbe.bind (witnesses _ _)
  intro
  apply BankActiveProbe.bind (fun _ => rfl)
  intro
  exact BankActiveProbe.bind (BankActiveProbe.check _ _) (fun _ _ => rfl)

theorem quiet (height count margin order : Ptr) (packed : Bool) :
    BankTrace.Silent (CancelWitness.access height count margin order packed) :=
  CancelIsolatedQuiet.silent (access _ _ _ _ _)

end Program.CancelWitnessQuiet
