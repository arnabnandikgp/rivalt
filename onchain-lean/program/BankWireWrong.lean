import BankWireExtra

namespace Program.BankWireWrong
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTrace BankWire BankWireSupport
variable {xs : List SerializedAccSpec}

theorem silent (a d pid : Ptr) (full : Bool) : Silent (OwnerWire.extra a d pid full) := by
  unfold OwnerWire.extra
  apply BankTrace.bind (original _ _)
  intro
  apply BankTrace.bind (signature _ _)
  intro
  apply BankTrace.bind (BankWireHeader.silent _ _ _)
  intro
  apply BankTrace.bind (require _ _)
  exact fun _ _ => rfl

theorem denied (valid : ValidSerializedInput s p xs len) (size : 8 ≤ len)
    (selected : (message s p xs len).take 8 = OwnerRetire.closeTag ∨
      (message s p xs len).take 8 = OwnerGrant.tag ∧ 49 ≤ len)
    (n : xs.length ≠ 2) : BankWireSupport.Refused s p := by
  by_cases small : xs.length < 2
  · unfold BankWireSupport.Refused
    rw [BankWirePair.other valid small]
    exact ⟨_,_,rfl,rfl,rfl⟩
  have path := BankWireExtra.route valid (by omega) size selected
  have no : ¬ GovernProof.Success (OwnerWire.entry p s) := by
    rintro ⟨_,ok⟩
    rw [path] at ok
    simp [BankWireExtra.check,OwnerWire.extra,bind_ok_iff,SolanaM.fail] at ok
  obtain ⟨code,u,err,visible⟩ := BankShape.rollback (s := s) no
  have trace : observed (OwnerWire.entry p s) = traceOf s := by
    rw [path]
    exact silent _ _ _ _ s
  rw [err] at trace
  exact ⟨code,u,err,trace,visible⟩

end Program.BankWireWrong
