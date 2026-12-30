import BankChildShape

namespace Program.BankChildAttempt
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTrace BankWire

theorem retire (m c : Ptr) : Silent (OwnerRoutes.retire m c) := by
  unfold OwnerRoutes.retire
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankQuiet.bump _ _)
  exact fun _ => BankQuiet.bump _ _

theorem route (o ma other ix pid n : Ptr) :
    Silent (OwnerRoutes.select o ma other ix pid OwnerCloseSpec.disc n) := by
  simp only [OwnerRoutes.select,OwnerCloseSpec.request.child,OwnerCloseSpec.request.other,
    Bool.false_eq_true,ite_false,OwnerRoutes.child,OwnerCloseSpec.disc,beq_self_eq_true,ite_true]
  apply BankTrace.bind (BankChecks.margin _ _ _ _)
  intro
  apply BankTrace.bind (BankChildTrace.position _ _ _)
  intro
  apply BankTrace.bind (BankChildTrace.arguments _ _ _)
  intro
  apply BankTrace.bind (BankChildTrace.leg _)
  intro
  apply BankTrace.bind (retire _ _)
  exact fun _ _ => rfl

theorem silent {xs : List SerializedAccSpec} (wire : ValidSerializedInput s p xs len)
    (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (three : xs.length = 3)
    (size : 8 ≤ len) (tag : (message s p xs len).take 8 = OwnerClose.tag) :
    observed (OwnerWire.entry p s) = traceOf s := by
  rw [BankWireMany.forwarded wire size (.inl tag) three]
  by_cases signed : s.mem (accPtr p xs 0) = ABI.nonDupMarker ∧
      s.readU8 (accPtr p xs 0 + ABI.accIsSignerOffset) ≠ 0
  · have info := (BankLayout.instruction wire low).2.1
    have disc := (AccountImage.tagEq info (by rw [message,length];exact size)
      OwnerCloseSpec.disc).mpr tag
    rw [OwnerRoutes.entry wire three signed.1 signed.2 size,disc]
    exact route _ _ _ _ _ _ s
  obtain ⟨_,_,err,quiet,_⟩ := BankCount.nonsigner wire three signed
  rw [err]
  exact quiet

end Program.BankChildAttempt
