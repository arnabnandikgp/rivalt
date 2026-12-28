import BankAdminAttempt

namespace Program.BankAdminCount
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTrace OwnerEvents
open BankAdminCheck
open BankAdminAttempt
variable {code : Ptr} {e : Governance.Env}

theorem other (wire : ValidSerializedInput s p xs len)
    (a : xs.length ≠ 4) (b : xs.length ≠ 5) (c : xs.length ≠ 6) :
    Govern.entry p s = .err Err.invalidAccountData s := by
  have num : Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq]
  have neq (i : Ptr) (no : xs.length ≠ i.toNat) : UInt64.ofNat xs.length ≠ i := by
    rw [Ne,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
    exact no
  simp only [Govern.entry,Bind.bind,SolanaM.bind,num,beq_iff_eq,neq 4 a,neq 5 b,ite_false]
  rw [beq_eq_false_iff_ne.mpr (neq 6 c)]
  rfl

def roleForm (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  len = 16 ∧ s.readU64 (OwnerPair.message p xs) = 0x974bd1a862a2df24

def revisionForm (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  len = 18 ∧ s.readU64 (OwnerPair.message p xs) = 0x9fc6950b7b1ffb52

theorem badRole (wire : ValidSerializedInput s p xs len) (count : xs.length = 4)
    (bad : ¬ roleForm s p xs len) : Govern.entry p s = .err Err.invalidAccountData s := by
  have num : Input.numAccounts p s = .ok 4 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq,count]
    rfl
  have parse := wire.parse4_valid (by omega)
  by_cases size : len = 16
  · have tag := fun yes => bad ⟨size,yes⟩
    unfold OwnerPair.message at tag
    simp [Govern.entry,Bind.bind,SolanaM.bind,num,parse,Owner.check,SolanaM.require,
      SolanaM.pure,SolanaM.fail,size,loadU64,rawLoadU64,ite_eq_right tag]
  simp [Govern.entry,Bind.bind,SolanaM.bind,num,parse,Owner.check,SolanaM.require,SolanaM.fail,size]

theorem badRevision (wire : ValidSerializedInput s p xs len) (count : xs.length = 6)
    (bad : ¬ revisionForm s p xs len) : Govern.entry p s = .err Err.invalidAccountData s := by
  have num : Input.numAccounts p s = .ok 6 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq,count]
    rfl
  have parse := wire.parse6_valid (by omega)
  by_cases size : len = 18
  · have tag := fun yes => bad ⟨size,yes⟩
    unfold OwnerPair.message at tag
    simp [Govern.entry,Bind.bind,SolanaM.bind,num,parse,Owner.check,SolanaM.require,
      SolanaM.pure,SolanaM.fail,size,loadU64,rawLoadU64,ite_eq_right tag]
  simp [Govern.entry,Bind.bind,SolanaM.bind,num,parse,Owner.check,SolanaM.require,
    SolanaM.pure,SolanaM.fail,size]

end Program.BankAdminCount
