import BankSetupForm

namespace Program.BankSetupParse
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankWire BankAuthority
variable {xs : List SerializedAccSpec} {ix : Bytes} {n : Ptr}
open BankSetupForm

def Matches (s : SvmState) (p len : Ptr) :=
  33 ≤ len ∧
  (s.readU64 p = 0xe82dfe6548ec11f2 ∧ s.readU8 (p+8) ≤ 1) ∧
  len = 33+4*(s.readU32 (p+29)).toUInt64

theorem funding (sz : ix.length = len.toNat) (im : BytesAt s p ix)
    (matchWord : Matches s p len) : Funding ix := by
  obtain ⟨large,⟨head,fast⟩,size⟩ := matchWord
  have big := UInt64.le_iff_toNat_le.mp large
  have low : 33 ≤ ix.length := by rw [sz];exact big
  let n := s.readU32 (p+29)
  refine ⟨n.toUInt64,(AccountImage.tagEq im (by omega) _).mp head,?_,?_,?_⟩
  · have bound := n.toNat_lt
    rw [sz,size,UInt64.toNat_add,UInt64.toNat_mul,
      show (4:Ptr).toNat = 4 by rfl,show (33:Ptr).toNat = 33 by rfl,
      UInt32.toNat_toUInt64]
    unfold n at *
    omega
  · rw [UInt32.toNat_toUInt64]
    exact (read32 im 29 low).symm
  · rw [← compressed low im];exact UInt8.le_iff_toNat_le.mp fast

theorem risk (h : BankObserved.Input s p xs len) (count : xs.length = 7)
    (no : ¬ Risk len (message s p xs len)) :
    Observe.entry p s = .err Err.invalidAccountData s := by
  have num : Input.numAccounts p s = .ok 7 s := by
    simp only [Input.numAccounts,rawLoadU64,h.wire.numAccsEq,count];rfl
  have parse := h.wire.parse7_valid (by omega)
  by_cases size : len = 10
  · have tag : s.readU64 (OwnerPair.message p xs) ≠ 0xec7b641c75a80439 := by
      have sz : (message s p xs len).length = 10 := by rw [message,BankWire.length,size];rfl
      intro head
      exact no ⟨size,(AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _).mp head⟩
    unfold OwnerPair.message at tag
    simp [Observe.entry,Observe.initRisk,Bind.bind,SolanaM.bind,num,parse,Owner.check,
      SolanaM.require,SolanaM.pure,SolanaM.fail,size,loadU64,rawLoadU64,tag]
  simp [Observe.entry,Observe.initRisk,Bind.bind,SolanaM.bind,num,parse,Owner.check,
    SolanaM.require,SolanaM.fail,size]

end Program.BankSetupParse
