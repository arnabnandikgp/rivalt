import BankObservationBody

namespace Program.BankObservationRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m st a code : Ptr} {profile : UInt8} {keys : Nat → Key}
open BankObservationInputs BankObservationFeed BankOriginal
open BankObservationRequired BankObservationDecision

/-! Counts 7 and 9 dispatch to the setup instructions. Cover all
remaining counts and every instruction length on the refresh route. -/
def Route (xs : List SerializedAccSpec) := xs.length ≠ 7 ∧ xs.length ≠ 9

theorem other (wire : ValidSerializedInput s p xs len) (route : Route xs)
    (a : xs.length ≠ 5) (b : xs.length ≠ 6) :
    Observe.entry p s = .err Err.invalidAccountData (start s) := by
  have num : Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq]
  have neq (i : Ptr) (no : xs.length ≠ i.toNat) : UInt64.ofNat xs.length ≠ i := by
    rw [Ne,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
    exact no
  have alloc : stackAlloc 40 s = .ok (ptr s) (start s) := rfl
  simp only [Observe.entry,Bind.bind,SolanaM.bind,num,beq_iff_eq,neq 9 route.2,neq 7 route.1,ite_false,
    alloc,neq 6 b]
  rw [beq_eq_false_iff_ne.mpr (neq 5 a)]
  rfl

theorem bad5 (wire : ValidSerializedInput s p xs len) (count : xs.length = 5)
    (bad : ¬ (8 ≤ len ∧ s.readU64 (OwnerPair.message p xs) = 0x0869fde3bedaff60)) :
    Observe.entry p s = .err Err.invalidAccountData (start s) := by
  have num : Input.numAccounts p s = .ok 5 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq,count]
    rfl
  have alloc : stackAlloc 40 s = .ok (ptr s) (start s) := rfl
  have parse := (valid wire).parse5_valid (by omega)
  by_cases size : 8 ≤ len
  · have tag : (start s).readU64 (OwnerPair.message p xs) ≠ 0x0869fde3bedaff60 := fun yes => bad ⟨size,yes⟩
    unfold OwnerPair.message at tag
    simp [Observe.entry,Bind.bind,SolanaM.bind,num,alloc,parse,Owner.check,SolanaM.require,
      SolanaM.pure,SolanaM.fail,decide_eq_true size,loadU64,rawLoadU64,ite_eq_right tag]
  simp [Observe.entry,Bind.bind,SolanaM.bind,num,alloc,parse,Owner.check,SolanaM.require,
    SolanaM.pure,SolanaM.fail,decide_eq_false size]

theorem bad6 (wire : ValidSerializedInput s p xs len) (count : xs.length = 6)
    (bad : ¬ (8 ≤ len ∧ s.readU64 (OwnerPair.message p xs) = 0xcc93e21ed8f19916)) :
    Observe.entry p s = .err Err.invalidAccountData (start s) := by
  have num : Input.numAccounts p s = .ok 6 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq,count]
    rfl
  have alloc : stackAlloc 40 s = .ok (ptr s) (start s) := rfl
  have parse := (valid wire).parse6_valid (by omega)
  by_cases size : 8 ≤ len
  · have tag : (start s).readU64 (OwnerPair.message p xs) ≠ 0xcc93e21ed8f19916 := fun yes => bad ⟨size,yes⟩
    unfold OwnerPair.message at tag
    simp [Observe.entry,Bind.bind,SolanaM.bind,num,alloc,parse,Owner.check,SolanaM.require,
      SolanaM.pure,SolanaM.fail,decide_eq_true size,loadU64,rawLoadU64,ite_eq_right tag]
  simp [Observe.entry,Bind.bind,SolanaM.bind,num,alloc,parse,Owner.check,SolanaM.require,
    SolanaM.fail,decide_eq_false size]

theorem malformed (h : BankObserved.Input s p xs len) (route : Route xs)
    (no : ¬ (8 ≤ len ∧ Selected xs (message s p xs len))) :
    Observe.entry p s = .err Err.invalidAccountData (start s) := by
  by_cases five : xs.length = 5
  · apply bad5 h.wire five
    rintro ⟨wide,tag⟩
    have size : (message s p xs len).length = len.toNat := BankWire.length ..
    have enough : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
    have eq : (message s p xs len).take 8 = fiveTag :=
      (AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _).mp tag
    exact no ⟨wide,.inl ⟨five,eq⟩⟩
  by_cases six : xs.length = 6
  · apply bad6 h.wire six
    rintro ⟨wide,tag⟩
    have size : (message s p xs len).length = len.toNat := BankWire.length ..
    have enough : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
    have eq : (message s p xs len).take 8 = sixTag :=
      (AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _).mp tag
    exact no ⟨wide,.inr ⟨six,eq⟩⟩
  exact other h.wire route five six

end Program.BankObservationRoute
