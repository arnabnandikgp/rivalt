import BankWireFramework

namespace Program.BankGrantShort
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankPair BankCalls BankWirePair BankWireSupport BankOwnerNames BankMandate
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a d : SerializedAccSpec} (env : BankOwner.Environment s p xs len r)
    (serial : BankAlias.Canonical xs keys)
    (size : 8 ≤ len) (tag : (message s p xs len).take 8 = OwnerGrant.tag)

theorem truncated (wire : ValidSerializedInput s p [a,d] len)
    (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (size : 8 ≤ len)
    (short : ¬ 49 ≤ len) (tag : (message s p [a,d] len).take 8 = OwnerGrant.tag) :
    OwnerWire.entry p s = call p a d len 0 s := by
  have num : Input.numAccounts p s = .ok 2 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq];rfl
  have parse := wire.parse2_valid (by simp)
  have image := (BankLayout.instruction wire low).2.1
  have word : s.readU64 (OwnerPair.message p [a,d]) = 0xb580eb6c4c2e1ef2 :=
    (AccountImage.tagEq image (by rw [message,length];exact UInt64.le_iff_toNat_le.mp size) _).mpr tag
  unfold OwnerPair.message at word
  simp only [OwnerWire.entry,Bind.bind,SolanaM.bind,num,enough,show ¬ ((2:Ptr) > 2) by decide,ite_false,beq_self_eq_true,ite_true,parse,
    size,short,loadU64,rawLoadU64,UInt64.add_zero,word,
    show ((0xb580eb6c4c2e1ef2 : Ptr) == 0x65c98451b3bd65eb) = false by decide,
    Bool.false_eq_true,ite_false]
  cases eq : call p a d len 0 s <;> unfold call OwnerPair.program OwnerPair.message at eq <;>
    rw [eq] <;> rfl


include env size tag in
theorem refused (short : ¬ 49 ≤ len) : Refused s p := by
  by_cases small : xs.length < 2
  · unfold Refused
    rw [BankWirePair.other env.wire small]
    exact ⟨_,_,rfl,rfl,rfl⟩
  have denied : ¬ GovernProof.Success (OwnerWire.entry p s) ∧
      observed (OwnerWire.entry p s) = traceOf s := by
    by_cases n : xs.length = 2
    · obtain ⟨a,d,rfl⟩ := BankOwner.two n
      rw [truncated env.wire (env.runtime a d rfl).aligned.below size short tag]
      refine ⟨?_,BankWireHeader.pair _ _ _ _ _ s⟩
      rintro ⟨_,ok⟩
      simp [call,OwnerWire.pair,bind_ok_iff,require_ok_iff] at ok
    rw [BankWireExtra.inspect env.wire (by omega) size (.inr ⟨tag,(decide_eq_false short).symm⟩)]
    refine ⟨?_,BankWireWrong.silent _ _ _ _ s⟩
    rintro ⟨_,ok⟩
    simp [BankWireExtra.check,OwnerWire.extra,bind_ok_iff,SolanaM.fail] at ok
  obtain ⟨code,u,err,visible⟩ := BankShape.rollback (s := s) denied.1
  have trace := denied.2
  rw [err] at trace
  exact ⟨code,u,err,trace,visible⟩

end Program.BankGrantShort
