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
theorem decode : OwnerWire.entry p s = .err Err.notEnoughAccountKeys s ∨
    ∃ width, OwnerWire.entry p s = call p a d len width s := by
  have num : Input.numAccounts p s = .ok 2 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq];rfl
  have parse := wire.parse2_valid (by simp)
  have ret (w : Ptr) :
      (call p a d len w >>= fun _ => pure ()) s = call p a d len w s := by
    simp only [Bind.bind,SolanaM.bind]
    cases call p a d len w s <;> rfl
  simp only [OwnerWire.entry,Bind.bind,SolanaM.bind,num,enough,show ¬ ((2:Ptr) > 2) by decide,
    ite_false,beq_self_eq_true,ite_true,parse,
    loadU64,UInt64.add_zero]
  split
  · simp only [SolanaM.bind,rawLoadU64]
    split
    · exact .inr ⟨8,ret 8⟩
    split
    · exact .inr ⟨_,ret (if len >= 49 then 49 else 0)⟩
    exact .inl rfl
  exact .inr ⟨len,ret len⟩

include h in
theorem inactive (dead : ∀ r o, Venue.Owner.margin r o (second s p a d) = false) :
    Refused s p := by
  rcases decode h.wire with err | ⟨width,step⟩
  · exact ⟨_,_,err,rfl,by rw [err]; rfl⟩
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
    exact BankWireHeader.pair (accPtr p [a,d] 0) (accPtr p [a,d] 1)
      (OwnerPair.program p [a,d] len) (OwnerPair.message p [a,d]) width s
  rw [err] at trace
  exact ⟨code,u,err,trace,visible⟩

end Program.BankWireReentry
