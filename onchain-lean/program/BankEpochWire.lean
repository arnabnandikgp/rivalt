import FundWire
import BankFundCodes

namespace Program.BankEpochWire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTable BankAuthority Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {v w : SvmState} {code : Ptr}

open SetupDispatch (advance)

def choose (p n msg len tag : Ptr) : SolanaM Unit :=
  if tag == 0x2d4b651970b192c8 then do
    SolanaM.require (n >= 8) Err.notEnoughAccountKeys
    SolanaM.require (len >= 168) Err.invalidInstructionData
    FundWire.report p n msg (msg+len)
  else do
    SolanaM.require (tag == 0x5a95e03abfb85181) Err.invalidInstructionData
    SolanaM.require (n >= 5) Err.notEnoughAccountKeys
    SolanaM.require (len >= 16) Err.invalidInstructionData
    FundWire.finalize p n msg (msg+len)

theorem route (wire : ValidSerializedInput s p xs len) (wide : 8 ≤ len) :
    FundWire.entry p s = choose p (UInt64.ofNat xs.length) (OwnerPair.message p xs) len
      (s.readU64 (OwnerPair.message p xs)) s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  have after : Input.skipAccounts (accPtr p xs 0) (UInt64.ofNat xs.length) s =
      .ok (afterAccsPtr p xs) s := by simpa using wire.skipAccounts_valid 0 (Nat.zero_le _)
  have num : Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq]
  have size : rawLoadU64 (afterAccsPtr p xs) s = .ok len s := by
    simp only [rawLoadU64,wire.ixLenEq]
  have allow : SolanaM.require (len >= 8) Err.invalidInstructionData s = .ok () s := by
    simp only [SolanaM.require,ge_iff_le,decide_eq_true wide,ite_true,SolanaM.pure]
  have read : rawLoadU64 (afterAccsPtr p xs+8) s =
      .ok (s.readU64 (OwnerPair.message p xs)) s := rfl
  unfold FundWire.entry
  rw [advance _ num,first,advance _ after,advance _ size,advance _ allow]
  rw [advance _ read]
  rfl

theorem decode (s : SvmState) (n a b x : Ptr) (f : SolanaM Unit) :
    (do
      SolanaM.require (n >= a) Err.notEnoughAccountKeys
      SolanaM.require (x >= b) Err.invalidInstructionData
      f) s =
    if a ≤ n then (if b ≤ x then f s else .err Err.invalidInstructionData s)
    else .err Err.notEnoughAccountKeys s := by
  by_cases many : a ≤ n <;> by_cases wide : b ≤ x <;>
    simp only [Bind.bind,SolanaM.bind,SolanaM.require,SolanaM.pure,SolanaM.fail,decide_eq_true_eq,
      ge_iff_le,many,wide,ite_true,ite_false]

variable (h : BankObserved.Input s p xs len)
include h

theorem report (tag : (message s p xs len).take 8 = FundSampleRoute.tag) :
    FundWire.entry p s =
      if 8 ≤ xs.length then
        if 168 ≤ len then FundWire.report p (UInt64.ofNat xs.length)
          (OwnerPair.message p xs) (OwnerPair.program p xs len) s
        else .err Err.invalidInstructionData s
      else .err Err.notEnoughAccountKeys s := by
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  have eq := congrArg List.length tag
  rw [List.length_take,show FundSampleRoute.tag.length = 8 by rfl] at eq
  have wide : 8 ≤ len.toNat := by omega
  have word : s.readU64 (OwnerPair.message p xs) = 0x2d4b651970b192c8 :=
    (AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _).mpr tag
  rw [route h.wire (UInt64.le_iff_toNat_le.mpr wide),word,choose,ite_eq_left (by decide),decode]
  have many : (8:Ptr) ≤ UInt64.ofNat xs.length ↔ 8 ≤ xs.length := by
    rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64];rfl
  simp only [many]

theorem finalize (tag : (message s p xs len).take 8 = FundFinalRoute.tag) :
    FundWire.entry p s =
      if 5 ≤ xs.length then
        if 16 ≤ len then FundWire.finalize p (UInt64.ofNat xs.length)
          (OwnerPair.message p xs) (OwnerPair.program p xs len) s
        else .err Err.invalidInstructionData s
      else .err Err.notEnoughAccountKeys s := by
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  have eq := congrArg List.length tag
  rw [List.length_take,show FundFinalRoute.tag.length = 8 by rfl] at eq
  have wide : 8 ≤ len.toNat := by omega
  have word : s.readU64 (OwnerPair.message p xs) = 0x5a95e03abfb85181 :=
    (AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _).mpr tag
  rw [route h.wire (UInt64.le_iff_toNat_le.mpr wide),word,choose,ite_eq_right (by decide)]
  have good : SolanaM.require ((0x5a95e03abfb85181:Ptr) == 0x5a95e03abfb85181)
      Err.invalidInstructionData s = .ok () s := rfl
  rw [advance _ good,decode]
  have many : (5:Ptr) ≤ UInt64.ofNat xs.length ↔ 5 ≤ xs.length := by
    rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64];rfl
  simp only [many]

end Program.BankEpochWire
