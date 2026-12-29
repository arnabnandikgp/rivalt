import BankSetupParse

namespace Program.BankSetupReject
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankWire BankAuthority
variable {xs : List SerializedAccSpec} {ix : Bytes} {n : Ptr}
open BankSetupForm BankSetupParse

theorem invalid (wire : ValidSerializedInput s p xs len) (count : xs.length = 9)
    (bad : ¬ Matches s (OwnerPair.message p xs) len) :
    Observe.entry p s = .err Err.invalidAccountData s := by
  have num : Input.numAccounts p s = .ok 9 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq,count];rfl
  have parse := ConstructiveCpiFwd.parse9_valid wire (by omega)
  by_cases size : 33 ≤ len
  · by_cases first : s.readU64 (OwnerPair.message p xs) = 0xe82dfe6548ec11f2 ∧
        s.readU8 (OwnerPair.message p xs+8) ≤ 1
    · have no : len ≠ 33+4*(s.readU32 (OwnerPair.message p xs+29)).toUInt64 :=
        fun yes => bad ⟨size,first,yes⟩
      unfold SvmState.readU8 OwnerPair.message at first no
      simp [Observe.entry,Observe.initFunding,Bind.bind,SolanaM.bind,num,parse,Owner.check,
        SolanaM.require,SolanaM.pure,SolanaM.fail,ge_iff_le,size,loadU64,rawLoadU64,
        loadU8,rawLoadU8,loadU32,rawLoadU32,first.1,first.2,no]
    unfold SvmState.readU8 OwnerPair.message at first
    simp [Observe.entry,Observe.initFunding,Bind.bind,SolanaM.bind,num,parse,Owner.check,
      SolanaM.require,SolanaM.pure,SolanaM.fail,ge_iff_le,size,loadU64,rawLoadU64,
      loadU8,rawLoadU8,first]
  simp [Observe.entry,Observe.initFunding,Bind.bind,SolanaM.bind,num,parse,Owner.check,
    SolanaM.require,SolanaM.fail,ge_iff_le,size]

theorem malformed (h : BankObserved.Input s p xs len) (count : xs.length = 9)
    (no : ¬ Funding (message s p xs len)) :
    Observe.entry p s = .err Err.invalidAccountData s := by
  apply invalid h.wire count
  exact fun valid => no (funding (BankWire.length ..) (BankLayout.instruction h.wire h.low).2.1 valid)

end Program.BankSetupReject
