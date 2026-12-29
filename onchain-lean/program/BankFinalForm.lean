import BankFinalizeChain

namespace Program.BankFinalForm
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundFinalAdmission FundFinalRoute
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {out : FundingWire.Final} {r : Raw}
open BankFinalize
open BankFinalizeResult
variable {a f x m : Raw} {c : RiskWire.Clock} {requested : Nat}
open GovernInput GovernLookup BankObserved BankOriginal
variable {d mp ap fp xp pid : Ptr}

/-! Count eight dispatches to sampling. Every remaining count must
select the five-account finalizer or fail before any writes or events. -/
def Selected (xs : List SerializedAccSpec) (len : Ptr) (ix : Bytes) :=
  xs.length = 5 ∧ len = 16 ∧ ix.take 8 = FundFinalRoute.tag

theorem other (wire : ValidSerializedInput s p xs len) (route : xs.length ≠ 8)
    (bad : xs.length ≠ 5) : Fund.entry p s = .err Err.invalidAccountData s := by
  have num : Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq]
  have neq (i : Ptr) (no : xs.length ≠ i.toNat) : UInt64.ofNat xs.length ≠ i := by
    rw [Ne,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
    exact no
  simp only [Fund.entry,Bind.bind,SolanaM.bind,num,beq_iff_eq,neq 8 route,ite_false]
  rw [beq_eq_false_iff_ne.mpr (neq 5 bad)]
  rfl

theorem bad5 (wire : ValidSerializedInput s p xs len) (count : xs.length = 5)
    (bad : ¬ (len = 16 ∧ s.readU64 (OwnerPair.message p xs) = 0x5a95e03abfb85181)) :
    Fund.entry p s = .err Err.invalidAccountData s := by
  have num : Input.numAccounts p s = .ok 5 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq,count]
    rfl
  have parse := wire.parse5_valid (by omega)
  by_cases size : len = 16
  · have sel : s.readU64 (OwnerPair.message p xs) ≠ 0x5a95e03abfb85181 := fun yes => bad ⟨size,yes⟩
    unfold OwnerPair.message at sel
    simp [Fund.entry,Bind.bind,SolanaM.bind,num,parse,Owner.check,SolanaM.require,
      SolanaM.pure,SolanaM.fail,size,loadU64,rawLoadU64,ite_eq_right sel]
  simp [Fund.entry,Bind.bind,SolanaM.bind,num,parse,Owner.check,SolanaM.require,
    SolanaM.pure,SolanaM.fail,size]

theorem malformed (h : BankObserved.Input s p xs len) (route : xs.length ≠ 8)
    (no : ¬ Selected xs len (message s p xs len)) :
    Fund.entry p s = .err Err.invalidAccountData s := by
  by_cases five : xs.length = 5
  · apply bad5 h.wire five
    rintro ⟨rfl,sel⟩
    have size : (message s p xs 16).length = 16 := BankWire.length ..
    exact no ⟨five,rfl,(AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1
      (by omega) _).mp sel⟩
  exact other h.wire route five

end Program.BankFinalForm
