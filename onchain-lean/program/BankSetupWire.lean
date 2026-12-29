import SetupDispatch
import BankRefreshSigned

namespace Program.BankSetupWire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire SetupDispatch ObserveSetup
variable {xs : List SerializedAccSpec}

theorem refresh (h : BankObserved.Input s p xs len) (sel : BankRefreshSigned.Selector s p xs len) :
    ObserveSetup.entry p s = ObserveWire.entry p s := by
  have bytes := (BankLayout.instruction h.wire h.low).2.1
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  have wide : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp sel.1
  rw [route h.wire sel.1]
  rcases sel.2 with tag|tag
  · have word : s.readU64 (OwnerPair.message p xs) = 0x0869fde3bedaff60 :=
      (AccountImage.tagEq bytes (by omega) _).mpr tag
    rw [word]
    rfl
  · have word : s.readU64 (OwnerPair.message p xs) = 0xcc93e21ed8f19916 :=
      (AccountImage.tagEq bytes (by omega) _).mpr tag
    rw [word]
    rfl

abbrev riskTag : Bytes := [57,4,168,117,28,100,123,236]
abbrev fundTag : Bytes := [242,17,236,72,101,254,45,232]

theorem risk (h : BankObserved.Input s p xs len)
    (tag : (message s p xs len).take 8 = riskTag) :
    ObserveSetup.entry p s = ObserveSetup.risk p (UInt64.ofNat xs.length)
      (OwnerPair.message p xs) len (OwnerPair.program p xs len) s := by
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  have eq := congrArg List.length tag
  rw [List.length_take,show riskTag.length = 8 by rfl] at eq
  have wide : 8 ≤ len.toNat := by omega
  have word : s.readU64 (OwnerPair.message p xs) = 0xec7b641c75a80439 :=
    (AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _).mpr tag
  rw [route h.wire (UInt64.le_iff_toNat_le.mpr wide),word]
  rfl

theorem funding (h : BankObserved.Input s p xs len)
    (tag : (message s p xs len).take 8 = fundTag) :
    ObserveSetup.entry p s = ObserveSetup.funding p (UInt64.ofNat xs.length)
      (OwnerPair.message p xs) len (OwnerPair.program p xs len) s := by
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  have eq := congrArg List.length tag
  rw [List.length_take,show fundTag.length = 8 by rfl] at eq
  have wide : 8 ≤ len.toNat := by omega
  have word : s.readU64 (OwnerPair.message p xs) = 0xe82dfe6548ec11f2 :=
    (AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _).mpr tag
  rw [route h.wire (UInt64.le_iff_toNat_le.mpr wide),word]
  rfl

end Program.BankSetupWire
