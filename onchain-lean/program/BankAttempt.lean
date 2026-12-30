import BankQuiet

namespace Program.BankAttempt
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

open BankTrace OwnerEvents

theorem select (ma ix n : Ptr) : Silent (OwnerPair.select ma ix n) := by
  unfold OwnerPair.select
  split
  · apply BankTrace.bind (fun _ => rfl)
    intro
    apply BankTrace.bind (require _ _)
    intro
    apply BankTrace.bind (BankQuiet.delegate _ _)
    exact fun _ _ => rfl
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  exact fun _ => BankQuiet.retire _

def pair (o ma ix n pid : Ptr) : SolanaM Unit := do
  requireNonDup o
  requireSigner o
  Owner.requireMargin o ma pid 6005
  OwnerPair.select (AccountView.dataPtr ma) ix n

theorem silent (o ma ix n pid : Ptr) : Silent (pair o ma ix n pid) := by
  unfold pair
  apply BankTrace.bind (original _ _)
  intro
  apply BankTrace.bind (signature _ _)
  intro
  apply BankTrace.bind (BankChecks.margin _ _ _ _)
  exact fun _ => select _ _ _

theorem attempted (wire : ValidSerializedInput s p [a,d] len) :
    observed (Owner.entry p s) = traceOf s := by
  have num : Input.numAccounts p s = .ok 2 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq]
    rfl
  have parse := wire.parse2_valid (by simp)
  rw [Owner.entry]
  simp only [Bind.bind,SolanaM.bind,num,beq_self_eq_true,ite_true,parse]
  exact silent (accPtr p [a,d] 0) (accPtr p [a,d] 1)
    (OwnerPair.message p [a,d]) len (OwnerPair.program p [a,d] len) s

theorem refused (h : BankCalls.Context s p a d len r) :
    (¬ BankCalls.Admitted s p a d len r) ↔
      ∃ code scratch, Owner.entry p s = .err code scratch ∧
        traceOf scratch = traceOf s ∧ OwnerReceipt.visible s (Owner.entry p s) = s := by
  rw [BankCalls.refused h]
  constructor
  · rintro ⟨code,u,err,rollback⟩
    have logs := attempted h.wire
    rw [err] at logs
    exact ⟨code,u,err,logs,rollback⟩
  · rintro ⟨code,u,err,_,rollback⟩
    exact ⟨code,u,err,rollback⟩

end Program.BankAttempt
