import BankRetireComplete

namespace Program.BankWireReentry
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankPair BankWire BankCalls
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a d : SerializedAccSpec} {q width : Ptr} {o m : Raw} {data : Bytes}
    (wire : ValidSerializedInput s p [a,d] len)
    (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
open BankWirePair OwnerAdmission
variable (h : Context s p a d len r) (link : Invocation s p a d len r)
    (init : OwnerPair.Initialized r (first s p a d) (second s p a d))
open BankWirePair BankWireSupport

include wire in
theorem decode : ∃ width, OwnerWire.entry p s = call p a d len width s := by
  have num : Input.numAccounts p s = .ok 2 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq];rfl
  have parse := wire.parse2_valid (by simp)
  have normal := (BankWirePair.normal wire).symm
  have ret (w : Ptr) :
      (call p a d len w >>= fun _ => pure ()) s = call p a d len w s := by
    simp only [Bind.bind,SolanaM.bind]
    cases call p a d len w s <;> rfl
  simp only [OwnerWire.entry,Bind.bind,SolanaM.bind,num,show ¬ ((2:Ptr) > 2) by decide,
    ite_false,beq_self_eq_true,ite_true,parse,
    loadU64,UInt64.add_zero]
  split
  · simp only [SolanaM.bind,rawLoadU64]
    split
    · exact ⟨8,ret 8⟩
    split
    · exact ⟨49,ret 49⟩
    exact ⟨len,normal⟩
  exact ⟨len,normal⟩

include h in
theorem inactive (dead : ∀ r o, Venue.Owner.margin r o (second s p a d) = false) :
    Refused s p := by
  obtain ⟨width,step⟩ := decode h.wire
  have no : ¬ GovernProof.Success (OwnerWire.entry p s) := by
    rintro ⟨t,ok⟩
    rw [step] at ok
    obtain ⟨inv,init⟩ := BankWirePrepared.required h ok
    obtain ⟨_,_,rule⟩ := BankWirePrepared.prepared inv init width
    rw [rule,dead] at ok
    contradiction
  obtain ⟨code,u,err,visible⟩ := BankShape.rollback (s := s) no
  have trace : observed (OwnerWire.entry p s) = traceOf s := by
    rw [step]
    exact BankAttempt.silent (accPtr p [a,d] 0) (accPtr p [a,d] 1) (OwnerPair.message p [a,d])
      width (OwnerPair.program p [a,d] len) s
  rw [err] at trace
  exact ⟨code,u,err,trace,visible⟩

end Program.BankWireReentry
