import BankChecks

namespace Program.BankQuiet
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

open BankTrace OwnerEvents

theorem loop (dst src n : Ptr) (k : Nat) (state : SvmState) :
    traceOf (sysMemcpy.loop dst src n k state) = traceOf state := by
  induction k generalizing state with
  | zero => rfl
  | succ k ih =>
    rw [sysMemcpy.loop]
    exact ih _

theorem copy (dst src n : Ptr) : Silent (memcpy dst src n) := by
  intro state
  unfold memcpy sysMemcpy
  split
  · rfl
  split
  · rfl
  · exact loop ..

theorem clock (buf : Ptr) : Silent (getClock buf) := by
  intro state
  unfold getClock sysGetClock
  split
  · rfl
  split <;> rfl

theorem bump (ma off : Ptr) : Silent (Owner.bump ma off) := by
  intro state
  rw [OwnerProof.bumpStep]
  split <;> rfl

theorem block (ptr n i : Ptr) : Silent (Owner.block ptr n i) := by
  intro state
  rw [OwnerProof.scan,OwnerProof.test]
  split <;> rfl

theorem clear (ma : Ptr) : Silent (Owner.clear ma) := by
  unfold Owner.clear
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (block _ _ _)
  intro
  apply BankTrace.bind (block _ _ _)
  intro
  apply BankTrace.bind (block _ _ _)
  exact fun _ => block _ _ _

theorem retire (ma : Ptr) : Silent (OwnerPair.retire ma) := by
  unfold OwnerPair.retire
  apply BankTrace.bind (clear _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (bump _ _)
  exact fun _ _ => rfl

theorem delegate (ma ix : Ptr) : Silent (Owner.delegate ma ix) := by
  unfold Owner.delegate
  iterate 6
    apply BankTrace.bind (fun _ => rfl)
    intro
  dsimp only
  split
  · apply BankTrace.bind (require _ _)
    intro
    apply BankTrace.bind (bump _ _)
    exact fun _ => copy _ _ _
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (clock _)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (bump _ _)
  exact fun _ => copy _ _ _

end Program.BankQuiet
